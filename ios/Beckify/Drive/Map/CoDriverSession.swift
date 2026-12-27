import BeckifyMath
import Foundation

/// One guided trip with a recorded co-driver: gathers what the app already
/// knows about the drive once a second, and plays what `CoDriver` picks.
/// Nothing here is sent anywhere; only which recordings were played is saved.
@MainActor
final class CoDriverSession {
    private var driver: CoDriver
    private let voice: VoiceGuidance
    private let startedAt: Date
    private var lastTick: Date
    private var movingSeconds = 0.0
    /// Driven on routes that a re-route has since replaced.
    private var earlierMeters = 0.0
    private(set) var reroutes = 0

    private static let heardKey = "beckify.drive.coDriver.heard"
    private static let signOffKey = "beckify.drive.coDriver.signOffs"

    init(voice: VoiceGuidance) {
        self.voice = voice
        startedAt = Self.clock()
        lastTick = startedAt
        driver = CoDriver(heard: UserDefaults.standard.dictionary(forKey: Self.heardKey) as? [String: Int] ?? [:])
    }

    /// Call for every fix, after its prompts have been spoken.
    func tick(engine: NavigationEngine, isRerouting: Bool, check: TripCheck.Result?, dashboard: DashboardModel, units: DriveUnitPreference) {
        let now = Self.clock()
        let speed = dashboard.liveSpeed?.kph
        let elapsed = now.timeIntervalSince(lastTick)
        lastTick = now
        if let speed, speed >= DriveSkillTracker.movingKph, elapsed > 0, elapsed <= 10 { movingSeconds += elapsed }

        guard let pack = voice.coDriverPack else { return }
        let spent = now.timeIntervalSince(startedAt)
        // From a standstill the car may be at town speed within seconds.
        let metersPerSecond = max((speed ?? 0) / 3.6, 11)
        let weather = dashboard.usableWeather
        let wind = weather.flatMap { now.timeIntervalSince($0.fetchedAt) < 3_600 ? $0.windSpeedMps : nil }
        let skill = dashboard.insights.skill
        let scene = CoDriver.Scene(
            speedKph: speed,
            secondsUntilPrompt: (engine.distanceToNextPromptMeters ?? 0) / metersPerSecond,
            isBusy: isRerouting || engine.phase != .enRoute || engine.isNearManeuver || !voice.isFree,
            secondsLeft: engine.estimatedTimeRemaining,
            totalSeconds: spent + engine.estimatedTimeRemaining,
            metersDone: earlierMeters + engine.distanceAlongMeters,
            saysMiles: units.speed == .mph,
            drivingSeconds: movingSeconds,
            chargePercent: dashboard.liveReading(.displayedSocPercent),
            fuelPercent: dashboard.liveReading(.fuelLevelPercent),
            isTight: check.map { $0.answer != .yes } ?? false,
            outsideC: dashboard.weatherCelsius,
            windMps: wind,
            isRaining: weather?.isRaining(now: now) ?? false,
            gradePercent: dashboard.insights.grade.gradePercent,
            packKW: dashboard.livePackKW,
            score: skill.score,
            hardStops: skill.harshBrakes
        )
        guard let remark = driver.remark(on: scene, at: now, level: DashboardPreferences.shared.coDriver, pack: pack) else { return }
        #if DEBUG
        NSLog("CoDriver %.0f s, %.0f s free, %.1f s long, %@: %@", spent, scene.secondsUntilPrompt, remark.line.seconds ?? 0, remark.key, remark.line.text)
        #endif
        voice.chat(remark.line)
        UserDefaults.standard.set(driver.heard, forKey: Self.heardKey)
    }

    func promptSpoken() { driver.promptSpoken(at: Self.clock()) }

    func rerouted(from old: NavigationEngine?) {
        reroutes += 1
        earlierMeters += old?.distanceAlongMeters ?? 0
    }

    /// The closing line that fits how the trip went, a different one each time.
    func signOff(destination: String?, score: Double?) -> String {
        let now = Self.clock()
        let fitting = CoDriver.signOffs(
            for: .init(
                seconds: now.timeIntervalSince(startedAt), score: score,
                isHome: destination?.lowercased() == "home", metTraffic: driver.metTraffic
            ),
            at: now
        )
        let count = UserDefaults.standard.integer(forKey: Self.signOffKey)
        UserDefaults.standard.set(count + 1, forKey: Self.signOffKey)
        return fitting[count % fitting.count]
    }

    #if DEBUG
    /// Set by the scripted drive, which skips the quiet stretches.
    static var scriptedNow: Date?
    #endif

    private static func clock() -> Date {
        #if DEBUG
        if let scriptedNow { return scriptedNow }
        #endif
        return Date()
    }
}
