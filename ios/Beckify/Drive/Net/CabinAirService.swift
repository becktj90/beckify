import BeckifyMath
import Foundation

/// An in-car air sensor plugs in here. Its readings replace the estimates.
protocol CabinAirSensing: AnyObject {
    var cabin: CabinAirState { get }
}

/// Outdoor air near the car, the suggestions drawn from it, and the cabin
/// filter log. Suggestions only: nothing here talks to the car.
///
/// Sends a location rounded to 0.01° to Open-Meteo, at most every 30 minutes
/// or 15 km. In the US, and only when the air is already poor, it also asks
/// the National Weather Service whether a smoke alert covers that point.
final class CabinAirService: ObservableObject {
    @Published var settings: CabinAirSettings {
        didSet {
            guard settings != oldValue else { return }
            save(settings, Key.settings)
            if !settings.enabled {
                task?.cancel()
                task = nil
                outdoor = nil
                smokeAlert = false
                advisor = CabinAirAdvisor()
                advice = nil
                defaults?.removeObject(forKey: Key.outdoor)
            }
        }
    }
    @Published private(set) var filter: CabinFilterLog
    @Published private(set) var outdoor: OutdoorAir?
    @Published private(set) var advice: CabinAirSuggestion?

    /// Set by route guidance.
    var tunnelAheadMeters: Double?
    /// Route prompts have the audio to themselves.
    var isGuiding = false
    weak var sensor: CabinAirSensing?

    private var advisor = CabinAirAdvisor()
    private var smokeAlert = false
    private var lastAttempt: Date?
    private var lastTick: Date?
    private var unsavedMiles = 0.0
    private var task: Task<Void, Never>?
    private let session: URLSession?
    private let defaults: UserDefaults?
    private lazy var voice = VoiceGuidance()

    private static let retryAfter: TimeInterval = 120

    private enum Key {
        static let settings = "beckify.drive.cabinAir.settings"
        static let filter = "beckify.drive.cabinAir.filter"
        static let outdoor = "beckify.drive.cabinAir.outdoor"
    }

    init(session: URLSession = .shared, defaults: UserDefaults = .standard) {
        self.session = session
        self.defaults = defaults
        func load<T: Decodable>(_ key: String) -> T? {
            defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
        }
        settings = load(Key.settings) ?? CabinAirSettings()
        filter = load(Key.filter) ?? CabinFilterLog()
        outdoor = load(Key.outdoor)
    }

    /// Fixture service for previews. No network, nothing saved.
    init(preview outdoor: OutdoorAir?, advice: CabinAirSuggestion? = nil) {
        session = nil
        defaults = nil
        settings = CabinAirSettings()
        filter = CabinFilterLog()
        self.outdoor = outdoor
        self.advice = advice
    }

    deinit {
        task?.cancel()
    }

    /// Once a second from the dashboard while Drive or CarPlay is running.
    func tick(now: Date, speedKph: Double?, point: DriveGeoPoint?, outsideC: Double?, unit: DriveTemperatureUnit) {
        guard session != nil else { return }
        let elapsed = lastTick.map { now.timeIntervalSince($0) } ?? 0
        lastTick = now
        let usable = outdoor.flatMap { $0.isUsable(now: now) ? $0 : nil }
        // Longer gaps are pauses, not distance driven.
        if let speedKph, elapsed > 0, elapsed <= 5 {
            addMiles(speedKph / DriveUnitPreference.kmPerMile * elapsed / 3_600, aqi: usable?.aqi)
        }
        guard settings.enabled else { return }

        let input = CabinAirInput(
            now: now, outdoor: usable, speedKph: speedKph, tunnelAheadMeters: tunnelAheadMeters,
            smokeAlert: smokeAlert, outsideC: outsideC, cabin: sensor?.cabin ?? CabinAirState(), temperatureUnit: unit
        )
        if let new = advisor.update(input, settings: settings), settings.voiceEnabled, !isGuiding {
            voice.speak(new.text, priority: .notice,
                        as: .air(new.kind, tunnelAhead: (input.tunnelAheadMeters ?? 0) > 0))
        }
        let current = advisor.advice(for: input, settings: settings)
        if current != advice { advice = current }
        if let point { refreshIfNeeded(at: point, now: now) }
    }

    func glance(now: Date) -> CabinAirGlance? {
        guard settings.enabled else { return nil }
        let usable = outdoor.flatMap { session == nil || $0.isUsable(now: now) ? $0 : nil }
        guard usable != nil || advice != nil else { return nil }
        return CabinAirGlance(outdoor: usable, advice: advice, highPollen: usable.flatMap(settings.highPollen))
    }

    // MARK: Filter

    func setFilter(_ updated: CabinFilterLog) {
        filter = updated
        unsavedMiles = 0
        save(filter, Key.filter)
    }

    private func addMiles(_ miles: Double, aqi: Double?) {
        guard filter.installedAt != nil, miles > 0 else { return }
        unsavedMiles += miles
        // A tenth of a mile at a time: often enough to lose nothing that
        // matters, rarely enough not to redraw or write every second.
        guard unsavedMiles >= 0.1 else { return }
        filter.add(miles: unsavedMiles, aqi: aqi)
        unsavedMiles = 0
        save(filter, Key.filter)
    }

    // MARK: Network

    private func refreshIfNeeded(at point: DriveGeoPoint, now: Date) {
        guard let session, task == nil else { return }
        if let outdoor, !outdoor.needsRefresh(now: now, latitude: point.latitude, longitude: point.longitude) { return }
        if let lastAttempt, now.timeIntervalSince(lastAttempt) < Self.retryAfter { return }
        guard let url = OutdoorAir.requestURL(latitude: point.latitude, longitude: point.longitude) else { return }
        lastAttempt = now
        let wantsSmoke = settings.smokeEnabled
        task = Task { @MainActor [weak self] in
            let air = await Self.fetch(url, session).flatMap {
                OutdoorAir.decode($0, latitude: point.latitude, longitude: point.longitude, fetchedAt: Date())
            }
            var smoke: Bool?
            if let air {
                if wantsSmoke, air.aqi > 100, air.dominant == .pm25,
                   let alerts = SmokeAlerts.requestURL(latitude: point.latitude, longitude: point.longitude) {
                    smoke = await Self.fetch(alerts, session).flatMap(SmokeAlerts.mentionsSmoke) ?? false
                } else {
                    smoke = false
                }
            }
            guard !Task.isCancelled, let self else { return }
            self.task = nil
            guard let air else { return }
            self.outdoor = air
            self.smokeAlert = smoke ?? false
            self.save(air, Key.outdoor)
        }
    }

    private static func fetch(_ url: URL, _ session: URLSession) async -> Data? {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
        return data
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        guard let defaults, let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }
}
