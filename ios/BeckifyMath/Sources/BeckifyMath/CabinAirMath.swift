import Foundation

// Cabin air guidance for Drive and CarPlay. Everything here is a suggestion:
// Beckify only reads from the car and cannot change its climate settings, nor
// can it see whether recirculation is on.
//
// Carbon monoxide is left out on purpose. The car has no CO sensor, and an
// outdoor model value must never look like a safety reading.

// MARK: Outdoor air

public enum AirPollutant: String, Codable, Sendable, CaseIterable {
    case pm25, pm10, ozone, nitrogenDioxide

    public var title: String {
        switch self {
        case .pm25: return "PM2.5"
        case .pm10: return "PM10"
        case .ozone: return "Ozone"
        case .nitrogenDioxide: return "NO₂"
        }
    }
}

/// US EPA bands for the 0–500 index.
public enum AirQualityBand: Int, Sendable, Comparable {
    case good, moderate, sensitive, unhealthy, veryUnhealthy, hazardous

    public init(aqi: Double) {
        switch aqi {
        case ...50: self = .good
        case ...100: self = .moderate
        case ...150: self = .sensitive
        case ...200: self = .unhealthy
        case ...300: self = .veryUnhealthy
        default: self = .hazardous
        }
    }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    public var title: String {
        switch self {
        case .good: return "Good"
        case .moderate: return "Moderate"
        case .sensitive: return "Sensitive groups"
        case .unhealthy: return "Unhealthy"
        case .veryUnhealthy: return "Very unhealthy"
        case .hazardous: return "Hazardous"
        }
    }
}

public enum PollenKind: String, Codable, Sendable, CaseIterable {
    case grass, birch, alder, ragweed

    public var title: String { rawValue.capitalized }
}

/// Modelled outdoor air from Open-Meteo (CAMS). An area estimate: outside
/// Europe one grid cell is about 45 km wide, so it cannot see one road.
public struct OutdoorAir: Equatable, Sendable, Codable {
    public var aqi: Double
    public var dominant: AirPollutant?
    /// µg/m³.
    public var pm25: Double?
    public var pm10: Double?
    public var ozone: Double?
    /// Grains/m³. Empty where the source has none, which is everywhere
    /// outside Europe.
    public var pollen: [PollenKind: Double]
    public var fetchedAt: Date
    /// The rounded point that was asked for, not the grid cell that answered.
    /// The cell's center can be tens of kilometers away, and measuring travel
    /// from it would refetch on every tick.
    public var latitude: Double
    public var longitude: Double

    public init(
        aqi: Double, dominant: AirPollutant? = nil, pm25: Double? = nil, pm10: Double? = nil, ozone: Double? = nil,
        pollen: [PollenKind: Double] = [:], fetchedAt: Date, latitude: Double = 0, longitude: Double = 0
    ) {
        self.aqi = aqi
        self.dominant = dominant
        self.pm25 = pm25
        self.pm10 = pm10
        self.ozone = ozone
        self.pollen = pollen
        self.fetchedAt = fetchedAt
        self.latitude = latitude
        self.longitude = longitude
    }

    public var band: AirQualityBand { AirQualityBand(aqi: aqi) }

    /// Fine particles in the unhealthy range that make up most of the
    /// particle mass. Smoke looks like this; so can heavy urban haze, which is
    /// why the wording says "likely".
    public var looksLikeSmoke: Bool {
        guard aqi > 150, dominant == .pm25, let pm25, let pm10, pm10 > 0 else { return false }
        return pm25 / pm10 >= 0.7
    }

    public static func requestURL(latitude: Double, longitude: Double) -> URL? {
        guard latitude.isFinite, longitude.isFinite, abs(latitude) <= 90, abs(longitude) <= 180 else { return nil }
        var components = URLComponents(string: "https://air-quality-api.open-meteo.com/v1/air-quality")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.2f", OpenMeteoCurrent.roundedCoordinate(latitude))),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", OpenMeteoCurrent.roundedCoordinate(longitude))),
            URLQueryItem(name: "current", value: "us_aqi_pm2_5,us_aqi_pm10,us_aqi_ozone,us_aqi_nitrogen_dioxide,pm2_5,pm10,ozone,alder_pollen,birch_pollen,grass_pollen,ragweed_pollen"),
        ]
        return components?.url
    }

    private struct Response: Decodable {
        struct Current: Decodable {
            let us_aqi_pm2_5: Double?
            let us_aqi_pm10: Double?
            let us_aqi_ozone: Double?
            let us_aqi_nitrogen_dioxide: Double?
            let pm2_5: Double?
            let pm10: Double?
            let ozone: Double?
            let alder_pollen: Double?
            let birch_pollen: Double?
            let grass_pollen: Double?
            let ragweed_pollen: Double?
        }
        let current: Current
    }

    public static func decode(_ data: Data, latitude: Double, longitude: Double, fetchedAt: Date) -> OutdoorAir? {
        guard let current = (try? JSONDecoder().decode(Response.self, from: data))?.current else { return nil }
        // The index is the highest of its parts, by definition.
        let parts: [(AirPollutant, Double?)] = [
            (.pm25, current.us_aqi_pm2_5), (.pm10, current.us_aqi_pm10),
            (.ozone, current.us_aqi_ozone), (.nitrogenDioxide, current.us_aqi_nitrogen_dioxide),
        ]
        let known = parts.compactMap { part in part.1.flatMap { $0.isFinite && $0 >= 0 ? (part.0, $0) : nil } }
        guard let worst = known.max(by: { $0.1 < $1.1 }) else { return nil }
        let counts: [(PollenKind, Double?)] = [
            (.grass, current.grass_pollen), (.birch, current.birch_pollen),
            (.alder, current.alder_pollen), (.ragweed, current.ragweed_pollen),
        ]
        var pollen: [PollenKind: Double] = [:]
        for (kind, count) in counts { if let count, count >= 0 { pollen[kind] = count } }
        return OutdoorAir(
            aqi: worst.1, dominant: worst.0, pm25: current.pm2_5, pm10: current.pm10, ozone: current.ozone,
            pollen: pollen, fetchedAt: fetchedAt,
            latitude: OpenMeteoCurrent.roundedCoordinate(latitude),
            longitude: OpenMeteoCurrent.roundedCoordinate(longitude)
        )
    }

    /// The source changes hourly at most, over tens of kilometers.
    public static let refreshAfter: TimeInterval = 30 * 60
    public static let refreshAfterKm = 15.0
    public static let usableFor: TimeInterval = 2 * 60 * 60

    public func needsRefresh(now: Date, latitude: Double, longitude: Double) -> Bool {
        let age = now.timeIntervalSince(fetchedAt)
        if age < 0 || age >= Self.refreshAfter { return true }
        return OpenMeteoCurrent.distanceKm(self.latitude, self.longitude, latitude, longitude) >= Self.refreshAfterKm
    }

    public func isUsable(now: Date) -> Bool {
        let age = now.timeIntervalSince(fetchedAt)
        return age >= 0 && age <= Self.usableFor
    }
}

/// US National Weather Service alerts that mention smoke.
public enum SmokeAlerts {
    /// Rough boxes around the areas the service covers, so a location is not
    /// sent to it from the rest of the world. They take in some of Canada and
    /// Mexico, where the service answers with an error.
    static func covers(latitude: Double, longitude: Double) -> Bool {
        let boxes: [(ClosedRange<Double>, ClosedRange<Double>)] = [
            (24...50, -125...(-66)),    // contiguous states
            (51...72, -180...(-129)),   // Alaska
            (18...23, -161...(-154)),   // Hawaii
            (17...19, -68...(-64)),     // Puerto Rico, US Virgin Islands
            (13...16, 144...146),       // Guam, Northern Marianas
        ]
        return boxes.contains { $0.0.contains(latitude) && $0.1.contains(longitude) }
    }

    /// Nil outside those areas.
    public static func requestURL(latitude: Double, longitude: Double) -> URL? {
        guard covers(latitude: latitude, longitude: longitude) else { return nil }
        var components = URLComponents(string: "https://api.weather.gov/alerts/active")
        components?.queryItems = [URLQueryItem(
            name: "point",
            value: String(format: "%.2f,%.2f", OpenMeteoCurrent.roundedCoordinate(latitude), OpenMeteoCurrent.roundedCoordinate(longitude))
        )]
        return components?.url
    }

    private struct Response: Decodable {
        struct Feature: Decodable {
            struct Properties: Decodable {
                let event: String?
                let headline: String?
                let description: String?
            }
            let properties: Properties
        }
        let features: [Feature]
    }

    /// Nil when the reply is not an alert list. An "Air Quality Alert" counts
    /// only when its text mentions smoke, since many are for ozone.
    public static func mentionsSmoke(_ data: Data) -> Bool? {
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        return response.features.contains { feature in
            let alert = feature.properties
            guard alert.event == "Dense Smoke Advisory" || alert.event == "Air Quality Alert" else { return false }
            return [alert.event, alert.headline, alert.description]
                .compactMap { $0 }
                .contains { $0.localizedCaseInsensitiveContains("smoke") }
        }
    }
}

// MARK: Cabin state

/// One cabin value and where it came from, so an in-car sensor can replace an
/// estimate without changing anything that reads it.
public struct CabinAirReading: Equatable, Sendable {
    public enum Source: String, Sendable {
        case estimate
        case vehicle
        case sensor
    }

    public var value: Double
    public var source: Source
    public var at: Date

    public init(_ value: Double, source: Source, at: Date) {
        self.value = value
        self.source = source
        self.at = at
    }

    /// Readings older than a minute are not used.
    public func current(at now: Date) -> Double? {
        let age = now.timeIntervalSince(at)
        return value.isFinite && age >= -1 && age <= 60 ? value : nil
    }
}

/// What is known about the air inside the car. All empty today: no supported
/// vehicle reports any of it. An in-car sensor fills these in.
public struct CabinAirState: Equatable, Sendable {
    public var co2PPM: CabinAirReading?
    public var pm25: CabinAirReading?
    public var humidityPercent: CabinAirReading?
    public var temperatureC: CabinAirReading?

    public init(
        co2PPM: CabinAirReading? = nil, pm25: CabinAirReading? = nil,
        humidityPercent: CabinAirReading? = nil, temperatureC: CabinAirReading? = nil
    ) {
        self.co2PPM = co2PPM
        self.pm25 = pm25
        self.humidityPercent = humidityPercent
        self.temperatureC = temperatureC
    }

    /// Dew point, °C (Magnus formula).
    public static func dewPointC(temperatureC: Double, humidityPercent: Double) -> Double? {
        guard temperatureC.isFinite, humidityPercent > 0, humidityPercent <= 100 else { return nil }
        let gamma = log(humidityPercent / 100) + 17.62 * temperatureC / (243.12 + temperatureC)
        return 243.12 * gamma / (17.62 - gamma)
    }
}

// MARK: Settings

public struct CabinAirSettings: Equatable, Sendable, Codable {
    public var enabled = true
    /// Above this US AQI, suggest recirculating.
    public var aqiLimit = 100.0
    /// µg/m³. 35.4 is the top of the EPA "moderate" band for PM2.5.
    public var pm25Limit = 35.0
    public var trafficEnabled = true
    /// At or below this average speed, traffic counts as congested.
    public var trafficSpeedKph = 16.0
    public var trafficMinutes = 4.0
    public var tunnelEnabled = true
    public var smokeEnabled = true
    /// How long after a recirculation suggestion to suggest fresh air.
    public var freshAirMinutes = 25.0
    /// Least time before the same suggestion can appear again.
    public var repeatMinutes = 20.0
    public var pollenEnabled = true
    /// Grains/m³, the start of "high" on the National Allergy Bureau scale.
    public var grassPollenLimit = 20.0
    public var treePollenLimit = 90.0
    public var weedPollenLimit = 50.0
    /// Used only with an in-car sensor.
    public var co2LimitPPM = 1_500.0
    public var hotCabinC = 35.0
    public var fogMarginC = 2.0
    public var voiceEnabled = false

    public init() {}

    /// Fields missing from saved settings keep their defaults, so adding one
    /// later does not reset the rest.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let saved = try? c.decode(T.self, forKey: key) { value = saved }
        }
        read(.enabled, &enabled)
        read(.aqiLimit, &aqiLimit)
        read(.pm25Limit, &pm25Limit)
        read(.trafficEnabled, &trafficEnabled)
        read(.trafficSpeedKph, &trafficSpeedKph)
        read(.trafficMinutes, &trafficMinutes)
        read(.tunnelEnabled, &tunnelEnabled)
        read(.smokeEnabled, &smokeEnabled)
        read(.freshAirMinutes, &freshAirMinutes)
        read(.repeatMinutes, &repeatMinutes)
        read(.pollenEnabled, &pollenEnabled)
        read(.grassPollenLimit, &grassPollenLimit)
        read(.treePollenLimit, &treePollenLimit)
        read(.weedPollenLimit, &weedPollenLimit)
        read(.co2LimitPPM, &co2LimitPPM)
        read(.hotCabinC, &hotCabinC)
        read(.fogMarginC, &fogMarginC)
        read(.voiceEnabled, &voiceEnabled)
    }

    public func highPollen(_ air: OutdoorAir) -> PollenKind? {
        guard pollenEnabled else { return nil }
        func limit(_ kind: PollenKind) -> Double {
            switch kind {
            case .grass: return grassPollenLimit
            case .birch, .alder: return treePollenLimit
            case .ragweed: return weedPollenLimit
            }
        }
        return PollenKind.allCases
            .filter { (air.pollen[$0] ?? 0) >= limit($0) }
            .max { (air.pollen[$0] ?? 0) / limit($0) < (air.pollen[$1] ?? 0) / limit($1) }
    }
}

// MARK: Suggestions

public struct CabinAirSuggestion: Equatable, Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case smoke, tunnel, outdoorAir, traffic
        case freshAir, longRecirculation
        case fogRisk, hotCabin, pollen
    }

    public var kind: Kind
    /// The big word on the tile.
    public var action: String
    /// Why, in a word or two, for the tile's corner.
    public var reason: String
    /// One line: the reason, then the one action. Also what VoiceOver reads.
    public var text: String

    public init(kind: Kind, action: String, reason: String, text: String) {
        self.kind = kind
        self.action = action
        self.reason = reason
        self.text = text
    }
}

public struct CabinAirInput: Equatable, Sendable {
    public var now: Date
    public var outdoor: OutdoorAir?
    public var speedKph: Double?
    /// Distance to a tunnel on the guided route; 0 inside it.
    public var tunnelAheadMeters: Double?
    public var smokeAlert: Bool
    public var outsideC: Double?
    public var cabin: CabinAirState
    public var temperatureUnit: DriveTemperatureUnit

    public init(
        now: Date, outdoor: OutdoorAir? = nil, speedKph: Double? = nil, tunnelAheadMeters: Double? = nil,
        smokeAlert: Bool = false, outsideC: Double? = nil, cabin: CabinAirState = CabinAirState(),
        temperatureUnit: DriveTemperatureUnit = .celsius
    ) {
        self.now = now
        self.outdoor = outdoor
        self.speedKph = speedKph
        self.tunnelAheadMeters = tunnelAheadMeters
        self.smokeAlert = smokeAlert
        self.outsideC = outsideC
        self.cabin = cabin
        self.temperatureUnit = temperatureUnit
    }
}

/// Decides when to suggest recirculating and when to suggest fresh air.
///
/// Each condition turns on at one level and off at a lower one, is announced
/// once per occurrence, and cannot repeat within `repeatMinutes`. While one
/// recirculation suggestion stands, further reasons are not announced: the
/// advice is already "recirculate". Smoke is the exception, once.
public struct CabinAirAdvisor: Equatable, Sendable {
    public static let tunnelLeadMeters = 800.0
    /// How long a suggestion stays on the tile.
    public static let displaySeconds: TimeInterval = 120
    /// Least time between any two suggestions.
    static let gapSeconds: TimeInterval = 60
    /// Parked, or no updates, for this long starts a new drive.
    static let newDriveAfter: TimeInterval = 10 * 60
    static let movingKph = 8.0

    public typealias Kind = CabinAirSuggestion.Kind

    /// Conditions that are on right now.
    public private(set) var active: Set<Kind> = []
    /// The latest suggestion, until `displaySeconds` pass.
    public private(set) var latest: CabinAirSuggestion?
    /// When Beckify last suggested recirculating. The car does not report
    /// whether the driver did, so time since then is an estimate.
    public private(set) var recirculatingSince: Date?

    private var announced: Set<Kind> = []
    private var lastSaid: [Kind: Date] = [:]
    private var latestAt: Date?
    private var lastUpdate: Date?
    private var lastMoving: Date?
    /// Last time the car made any real progress, creeping included. A
    /// drive is established at `movingKph`, but stop-and-go traffic below
    /// that must not look like the car was parked and the drive ended.
    private var lastProgress: Date?
    private var averageKph: Double?
    private var slowSince: Date?
    private var lastCreep: Date?
    private var pollenDay: Date?

    public init() {}

    public var isDriving: Bool { lastMoving != nil }

    /// Returns a suggestion only at the moment it is first made.
    public mutating func update(
        _ input: CabinAirInput, settings: CabinAirSettings, calendar: Calendar = .current
    ) -> CabinAirSuggestion? {
        let now = input.now
        startNewDriveIfNeeded(now)
        let elapsed = lastUpdate.map { max(0, now.timeIntervalSince($0)) } ?? 0
        lastUpdate = now
        if let latestAt, now.timeIntervalSince(latestAt) >= Self.displaySeconds { latest = nil }
        guard settings.enabled else {
            self = CabinAirAdvisor()
            return nil
        }
        if let speed = input.speedKph, speed.isFinite, speed >= Self.movingKph { lastMoving = now }
        if let speed = input.speedKph, speed.isFinite, speed >= 3 { lastProgress = now }

        updateActive(input, elapsed: elapsed, settings: settings)
        announced.formIntersection(active)

        guard let kind = nextKind(input, settings: settings, calendar: calendar) else { return nil }
        return say(kind, input: input, settings: settings, calendar: calendar)
    }

    private mutating func startNewDriveIfNeeded(_ now: Date) {
        let last = [lastUpdate, lastProgress].compactMap { $0 }.min()
        guard let last else { return }
        let gap = now.timeIntervalSince(last)
        guard gap < 0 || gap >= Self.newDriveAfter else { return }
        let day = pollenDay
        let said = lastSaid
        self = CabinAirAdvisor()
        pollenDay = day
        lastSaid = gap < 0 ? [:] : said
    }

    private mutating func updateActive(_ input: CabinAirInput, elapsed: TimeInterval, settings: CabinAirSettings) {
        let now = input.now
        func set(_ kind: Kind, on: Bool, off: Bool) {
            if active.contains(kind) {
                if off { active.remove(kind) }
            } else if on {
                active.insert(kind)
            }
        }

        // Outdoor air, with a gap between the on and off levels.
        if let air = input.outdoor {
            let pm = air.pm25 ?? 0
            // A cabin sensor that already reads clean means nothing is needed.
            let cabinClean = input.cabin.pm25?.current(at: now).map { $0 <= settings.pm25Limit / 3 } ?? false
            set(
                .outdoorAir,
                on: (air.aqi > settings.aqiLimit || pm > settings.pm25Limit) && !cabinClean,
                off: air.aqi <= settings.aqiLimit * 0.85 && pm <= settings.pm25Limit * 0.8
            )
        } else {
            active.remove(.outdoorAir)
        }
        let smoky = settings.smokeEnabled && (input.smokeAlert || input.outdoor?.looksLikeSmoke == true)
        set(.smoke, on: smoky, off: !settings.smokeEnabled || (!input.smokeAlert && (input.outdoor?.aqi ?? 0) <= 135))

        // Traffic, from a two-minute running average so one red light or one
        // short gap does not count.
        if let speed = input.speedKph, speed.isFinite, speed >= 0 {
            let weight = 1 - exp(-elapsed / 120)
            if speed >= 3 { lastCreep = now }
            averageKph = averageKph.map { $0 + (speed - $0) * weight } ?? speed
        } else {
            averageKph = nil
        }
        // A car that has not crept forward for two minutes is parked. Without
        // this, the average sliding down after parking looks like traffic.
        let creeping = lastCreep.map { now.timeIntervalSince($0) < 120 } ?? false
        let congested = creeping && (averageKph.map { $0 <= settings.trafficSpeedKph } ?? false)
        if !congested { slowSince = nil } else if slowSince == nil, isDriving { slowSince = now }
        let slowFor = slowSince.map { now.timeIntervalSince($0) } ?? 0
        set(
            .traffic,
            on: settings.trafficEnabled && slowSince != nil && slowFor >= settings.trafficMinutes * 60,
            off: !settings.trafficEnabled || (averageKph.map { $0 >= settings.trafficSpeedKph * 1.75 } ?? true) || !creeping
        )

        let tunnel = settings.tunnelEnabled ? input.tunnelAheadMeters : nil
        // Between two tunnels the engine reports the distance to the next
        // one, not nil, so "no tunnel" cannot be the only way off: clear
        // once the next tunnel is well outside the approach range, with a
        // gap between the on and off distances so it does not flap.
        set(.tunnel, on: tunnel.map { $0 <= Self.tunnelLeadMeters } ?? false, off: tunnel.map { $0 > Self.tunnelLeadMeters * 1.5 } ?? true)

        // These two need cabin readings no supported car reports yet.
        let cabinC = input.cabin.temperatureC?.current(at: now)
        let spread: Double? = {
            guard let cabinC, let outsideC = input.outsideC,
                  let humidity = input.cabin.humidityPercent?.current(at: now),
                  let dew = CabinAirState.dewPointC(temperatureC: cabinC, humidityPercent: humidity) else { return nil }
            // The windshield is taken to be at the outside temperature.
            return outsideC - dew
        }()
        set(
            .fogRisk,
            on: spread.map { $0 <= settings.fogMarginC } ?? false,
            off: spread.map { $0 >= settings.fogMarginC + 2 } ?? true
        )
        let hot = cabinC.map { $0 >= settings.hotCabinC && $0 >= (input.outsideC ?? $0 - 5) + 5 } ?? false
        set(.hotCabin, on: hot && !isDriving, off: cabinC.map { $0 < settings.hotCabinC - 3 } ?? true)
    }

    private static let recirculationKinds: [Kind] = [.smoke, .tunnel, .outdoorAir, .traffic]

    private func canSay(_ kind: Kind, _ now: Date, _ settings: CabinAirSettings) -> Bool {
        if let latestAt, now.timeIntervalSince(latestAt) < Self.gapSeconds { return false }
        guard let last = lastSaid[kind] else { return true }
        return now.timeIntervalSince(last) >= settings.repeatMinutes * 60
    }

    private func nextKind(_ input: CabinAirInput, settings: CabinAirSettings, calendar: Calendar) -> Kind? {
        let now = input.now
        func ready(_ kind: Kind) -> Bool {
            active.contains(kind) && !announced.contains(kind) && canSay(kind, now, settings)
        }
        if ready(.fogRisk) { return .fogRisk }
        if ready(.hotCabin) { return .hotCabin }
        // Everything below is about a drive in progress.
        guard isDriving else { return nil }

        let reasons = Self.recirculationKinds.filter(active.contains)
        let since = recirculatingSince.map { now.timeIntervalSince($0) }
        let limit = settings.freshAirMinutes * 60
        let stuffy = input.cabin.co2PPM?.current(at: now).map { $0 >= settings.co2LimitPPM } ?? false
        if reasons.isEmpty {
            // The timer alone must not produce "the air is fine" when the
            // outdoor reading is missing: unknown is not the same as clear.
            // A stuffy cabin is its own reason and needs no outdoor data.
            let outdoorKnownOK = input.outdoor.map {
                $0.aqi <= settings.aqiLimit && ($0.pm25 ?? 0) <= settings.pm25Limit
            } ?? false
            let timerDue = (since.map { $0 >= limit } ?? false) && outdoorKnownOK
            if stuffy || timerDue, canSay(.freshAir, now, settings) { return .freshAir }
        } else if stuffy || (since.map { $0 >= limit * 2 } ?? false), canSay(.longRecirculation, now, settings) {
            // The air outside has not cleared, but a closed cabin still gets
            // stuffy, and it was Beckify that suggested closing it.
            return .longRecirculation
        }

        if recirculatingSince == nil {
            if let kind = Self.recirculationKinds.first(where: ready) { return kind }
        } else if ready(.smoke) {
            return .smoke
        }

        if let air = input.outdoor, settings.highPollen(air) != nil,
           pollenDay != calendar.startOfDay(for: now), canSay(.pollen, now, settings) {
            return .pollen
        }
        return nil
    }

    private mutating func say(
        _ kind: Kind, input: CabinAirInput, settings: CabinAirSettings, calendar: Calendar
    ) -> CabinAirSuggestion {
        let now = input.now
        switch kind {
        case .smoke, .tunnel, .outdoorAir, .traffic:
            if recirculatingSince == nil { recirculatingSince = now }
        case .freshAir:
            recirculatingSince = nil
        case .longRecirculation:
            recirculatingSince = now
        case .pollen:
            pollenDay = calendar.startOfDay(for: now)
        case .fogRisk, .hotCabin:
            break
        }
        announced.insert(kind)
        // The other reasons on right now are covered by the same advice.
        if Self.recirculationKinds.contains(kind) {
            announced.formUnion(active.intersection(Self.recirculationKinds).subtracting([.smoke]))
        }
        lastSaid[kind] = now
        latestAt = now
        let suggestion = Self.suggestion(kind, input: input, settings: settings)
        latest = suggestion
        return suggestion
    }

    /// The advice to show now: a recent suggestion, else the strongest reason
    /// that still holds.
    public func advice(for input: CabinAirInput, settings: CabinAirSettings) -> CabinAirSuggestion? {
        guard settings.enabled else { return nil }
        if let latest { return latest }
        guard isDriving else { return nil }
        return Self.recirculationKinds.first(where: active.contains).map {
            Self.suggestion($0, input: input, settings: settings)
        }
    }

    static func suggestion(_ kind: Kind, input: CabinAirInput, settings: CabinAirSettings) -> CabinAirSuggestion {
        func make(_ action: String, _ reason: String, _ text: String) -> CabinAirSuggestion {
            CabinAirSuggestion(kind: kind, action: action, reason: reason, text: text)
        }
        switch kind {
        case .smoke:
            return make("RECIRC", "Smoke", input.smokeAlert
                ? "Smoke alert in this area. Consider recirculating."
                : "Smoke likely in this area. Consider recirculating.")
        case .tunnel:
            return make("RECIRC", "Tunnel", (input.tunnelAheadMeters ?? 0) > 0
                ? "Tunnel ahead. Consider recirculating."
                : "In a tunnel. Consider recirculating.")
        case .outdoorAir:
            let level = input.outdoor.map { "AQI \(Int($0.aqi.rounded()))" } ?? "Poor air"
            return make("RECIRC", level, "\(level) outside. Consider recirculating.")
        case .traffic:
            return make("RECIRC", "Traffic", "Slow traffic, likely more exhaust. Consider recirculating.")
        case .freshAir:
            return input.outdoor != nil
                ? make("FRESH", "Air is OK", "Outdoor air is OK. If recirculating, switch to fresh air.")
                : make("FRESH", "Freshen up", "Cabin air is stuffy. If recirculating, let in some fresh air.")
        case .longRecirculation:
            return make("FRESH", "Briefly", "If still recirculating, let in fresh air briefly.")
        case .fogRisk:
            return make("DEFOG", "Fog risk", "Windshield may fog soon. Consider defrost or AC.")
        case .hotCabin:
            let unit = input.temperatureUnit
            let reading = input.cabin.temperatureC.map {
                " \(Int((unit == .fahrenheit ? $0.value * 9 / 5 + 32 : $0.value).rounded()))\(" " + unit.label)"
            } ?? " hot"
            return make("VENT", "Hot cabin", "Cabin is\(reading). Consider venting it first.")
        case .pollen:
            let name = input.outdoor.flatMap(settings.highPollen)?.title ?? "Local"
            return make("WINDOWS", "Pollen", "\(name) pollen is high. Consider windows up and recirculating.")
        }
    }
}

/// What the tile draws.
public struct CabinAirGlance: Equatable, Sendable {
    public var outdoor: OutdoorAir?
    public var advice: CabinAirSuggestion?
    public var highPollen: PollenKind?

    public init(outdoor: OutdoorAir?, advice: CabinAirSuggestion?, highPollen: PollenKind? = nil) {
        self.outdoor = outdoor
        self.advice = advice
        self.highPollen = highPollen
    }
}

// MARK: Tunnels

extension NavigationEngine {
    /// A tunnel named in the route's own instructions ("Take the Lincoln
    /// Tunnel"). MapKit does not mark tunnels, so unnamed ones are missed.
    /// A named step can run on past its tunnel, so only its first part counts.
    static let tunnelSpanMeters = 4_000.0

    /// Distance to the next named tunnel, 0 inside it, nil when none is left.
    public var tunnelAheadMeters: Double? {
        for (step, start) in zip(route.steps, stepStarts) where Self.namesTunnel(step.instructions) {
            let end = start + min(step.distanceMeters, Self.tunnelSpanMeters)
            if distanceAlongMeters < end { return max(0, start - distanceAlongMeters) }
        }
        return nil
    }

    static func namesTunnel(_ text: String) -> Bool {
        let words = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter }
        // A street named for a tunnel ("Tunnel Rd") is not one.
        let streets: Set<Substring> = ["rd", "road", "st", "street", "ave", "avenue", "blvd", "way", "ln", "lane", "dr", "drive", "hill"]
        return words.indices.contains { index in
            guard ["tunnel", "tunel"].contains(words[index]) else { return false }
            return !(words.indices.contains(index + 1) && streets.contains(words[index + 1]))
        }
    }
}

// MARK: Cabin filter

/// Miles on the cabin filter, counted more heavily in dirty air. The wear
/// weighting is an estimate; the interval is the car maker's.
public struct CabinFilterLog: Equatable, Sendable, Codable {
    public var installedAt: Date?
    /// Miles since the change, including any the owner entered.
    public var miles: Double
    /// The same miles, each weighted by the air it was driven through.
    public var weightedMiles: Double
    /// Bolt EV/EUV manual: 22,500 miles or 24 months, sooner in heavy traffic
    /// or poor air.
    public var ratedMiles: Double
    public var ratedMonths: Double

    public init(
        installedAt: Date? = nil, miles: Double = 0, weightedMiles: Double? = nil,
        ratedMiles: Double = 22_500, ratedMonths: Double = 24
    ) {
        self.installedAt = installedAt
        self.miles = miles
        self.weightedMiles = weightedMiles ?? miles
        self.ratedMiles = ratedMiles
        self.ratedMonths = ratedMonths
    }

    /// 1 up to AQI 50, then in proportion, to a cap of 6. Unknown air counts 1.
    public static func weight(aqi: Double?) -> Double {
        guard let aqi, aqi.isFinite else { return 1 }
        return min(6, max(1, aqi / 50))
    }

    public mutating func add(miles: Double, aqi: Double?) {
        guard installedAt != nil, miles.isFinite, miles > 0 else { return }
        self.miles += miles
        weightedMiles += miles * Self.weight(aqi: aqi)
    }

    public enum Status: String, Sendable { case notSet, fine, soon, due }

    /// Share of the interval used, by weighted miles or by age, whichever is more.
    public func used(now: Date) -> Double? {
        guard let installedAt, ratedMiles > 0, ratedMonths > 0 else { return nil }
        let months = max(0, now.timeIntervalSince(installedAt)) / (30.44 * 86_400)
        return max(weightedMiles / ratedMiles, months / ratedMonths)
    }

    public func status(now: Date) -> Status {
        guard let used = used(now: now) else { return .notSet }
        return used >= 1 ? .due : (used >= 0.85 ? .soon : .fine)
    }
}
