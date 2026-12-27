import Foundation

/// Decides when a recorded co-driver says something, and what about.
///
/// Every remark is tied to something the app knows about the drive, and
/// directions come first: a line starts only when it can end before the next
/// prompt, and never while the driver is busy.
public struct CoDriver: Equatable, Sendable {
    public enum Chattiness: String, CaseIterable, Sendable {
        case off, some, plenty

        /// Seconds of quiet before a remark about something happening now,
        /// and before one that only passes the time.
        var gaps: (event: Double, idle: Double) {
            switch self {
            case .off: return (.infinity, .infinity)
            case .some: return (240, 600)
            case .plenty: return (90, 210)
            }
        }
    }

    /// The drive as it is now. Nil means the app has no reading.
    public struct Scene: Equatable, Sendable {
        public var speedKph: Double?
        /// Time until guidance next speaks at this speed.
        public var secondsUntilPrompt: Double
        /// Braking, turning or close to a maneuver.
        public var isBusy: Bool
        public var secondsLeft: Double
        /// The whole route, from where guidance began.
        public var totalSeconds: Double
        public var metersDone: Double
        public var saysMiles: Bool
        public var drivingSeconds: Double
        public var chargePercent: Double?
        public var fuelPercent: Double?
        public var isTight: Bool
        public var outsideC: Double?
        public var windMps: Double?
        public var isRaining: Bool
        public var gradePercent: Double?
        /// Below zero is going back into the battery.
        public var packKW: Double?
        public var score: Double?
        /// Hard stops so far, by the driver score's count.
        public var hardStops: Int

        public init(
            speedKph: Double? = nil, secondsUntilPrompt: Double = .infinity, isBusy: Bool = false,
            secondsLeft: Double, totalSeconds: Double, metersDone: Double, saysMiles: Bool = true, drivingSeconds: Double = 0,
            chargePercent: Double? = nil, fuelPercent: Double? = nil, isTight: Bool = false,
            outsideC: Double? = nil, windMps: Double? = nil, isRaining: Bool = false,
            gradePercent: Double? = nil, packKW: Double? = nil, score: Double? = nil, hardStops: Int = 0
        ) {
            self.speedKph = speedKph
            self.secondsUntilPrompt = secondsUntilPrompt
            self.isBusy = isBusy
            self.secondsLeft = secondsLeft
            self.totalSeconds = totalSeconds
            self.metersDone = metersDone
            self.saysMiles = saysMiles
            self.drivingSeconds = drivingSeconds
            self.chargePercent = chargePercent
            self.fuelPercent = fuelPercent
            self.isTight = isTight
            self.outsideC = outsideC
            self.windMps = windMps
            self.isRaining = isRaining
            self.gradePercent = gradePercent
            self.packKW = packKW
            self.score = score
            self.hardStops = hardStops
        }
    }

    /// The names a voice pack files its lines under.
    public enum Moment {
        static let minutesLeft = [120, 90, 60, 45, 30, 20, 15, 10]
        static let milesDone = [200, 150, 100, 50, 25]
        static let charge = [10, 20, 30, 50, 80]
        static let fuel = [10, 25, 50]
        static let dayparts = ["morning", "lunch", "afternoon", "evening", "night"]
        static let holidays = ["nochebuena", "christmas", "newYear", "july4", "halloween", "thanksgiving"]

        /// Everything `remark` can ask a pack for.
        /// Built in steps: as one expression it took older compilers too long to check.
        public static let allKeys: [String] = {
            var keys: [String] = [
                "tight", "hardStop", "movingAgain", "longLight", "traffic", "almostThere", "halfway", "longWay", "twoHours", "hourIn",
                "downhillCharging", "downhill", "uphill", "rough", "smooth", "highway", "rain", "hot", "cold", "windy", "weekend",
            ]
            for minutes in minutesLeft { keys.append("minutesLeft.\(minutes)") }
            for miles in milesDone { keys.append("milesDone.\(miles)") }
            for percent in charge { keys.append("charge.\(percent)") }
            for percent in fuel { keys.append("fuel.\(percent)") }
            keys += holidays
            keys += dayparts
            keys += ["story", "aside"]
            return keys
        }()
    }

    public struct Remark: Equatable, Sendable {
        public let key: String
        public let line: NavVoicePack.Line
    }

    /// How many lines of each kind have been played, so every alternate comes
    /// round before one repeats. The app keeps it between drives.
    public private(set) var heard: [String: Int]

    private let calendar: Calendar
    private var said: Set<String> = []
    private var startedAt: Date?
    private var promptAt: Date?
    private var spokeAt: Date?
    private var lastIdleKey: String?
    private var storiesSinceAside = 0

    // What it takes a while to notice.
    private var lastAt: Date?
    private var stoppedFor = 0.0
    private var fastFor = 0.0
    private var climbFor = 0.0
    private var dropFor = 0.0
    private var recoverFor = 0.0
    /// Speed averaged over about two minutes, to tell a jam from one light.
    private var pace: Double?
    private var pacedFor = 0.0
    private var inJam = false
    private var jamEndedAt: Date?
    private var hardStops: Int?
    private var hardStopAt: Date?
    private var firstCharge: Double?
    private var firstFuel: Double?
    /// True once a jam was met, for the sign-off.
    public private(set) var metTraffic = false

    /// Quiet after setting off, while the first directions are read.
    static let settleSeconds = 45.0
    static let quietAfterPrompt = 20.0
    /// Left free between the end of a line and the next prompt.
    static let marginSeconds = 4.0

    public init(calendar: Calendar = .current, heard: [String: Int] = [:]) {
        self.calendar = calendar
        self.heard = heard
    }

    /// Call when guidance speaks, so a remark does not follow on its heels.
    public mutating func promptSpoken(at now: Date) { promptAt = now }

    /// Call about once a second. Returns a line to play now, or nil.
    public mutating func remark(on scene: Scene, at now: Date, level: Chattiness, pack: NavVoicePack) -> Remark? {
        notice(scene, at: now)
        guard level != .off, !scene.isBusy,
              let startedAt, now.timeIntervalSince(startedAt) >= Self.settleSeconds,
              promptAt.map({ now.timeIntervalSince($0) >= Self.quietAfterPrompt }) ?? true
        else { return nil }
        let quiet = spokeAt.map { now.timeIntervalSince($0) } ?? .infinity

        var keys: [String] = []
        // Worth saying even soon after another remark, or not at all.
        if let hardStopAt, (8...40).contains(now.timeIntervalSince(hardStopAt)), quiet >= 30 { keys.append("hardStop") }
        if quiet >= level.gaps.event { keys += events(scene, at: now) }
        if quiet >= level.gaps.idle { keys += pastimes(at: now) }

        for key in keys where !said.contains(key) {
            guard let line = nextLine(key, in: pack, within: scene.secondsUntilPrompt - Self.marginSeconds) else { continue }
            spokeAt = now
            switch key {
            case "story": storiesSinceAside += 1
            case "aside": storiesSinceAside = 0
            default: said.insert(key)
            }
            lastIdleKey = key
            return Remark(key: key, line: line)
        }
        return nil
    }

    /// The next alternate that fits the time.
    private mutating func nextLine(_ key: String, in pack: NavVoicePack, within seconds: Double) -> NavVoicePack.Line? {
        guard let lines = pack.lines[key], !lines.isEmpty else { return nil }
        let start = heard[key] ?? 0
        for step in lines.indices {
            let line = lines[(start + step) % lines.count]
            // A line that doesn't say how long it runs is taken to be long.
            guard (line.seconds ?? 30) <= seconds else { continue }
            heard[key] = start + step + 1
            return line
        }
        return nil
    }

    // MARK: Noticing

    private mutating func notice(_ scene: Scene, at now: Date) {
        if startedAt == nil { startedAt = now }
        let elapsed = lastAt.map { now.timeIntervalSince($0) } ?? 0
        lastAt = now
        firstCharge = firstCharge ?? scene.chargePercent
        firstFuel = firstFuel ?? scene.fuelPercent
        if let hardStops, scene.hardStops > hardStops { hardStopAt = now }
        hardStops = scene.hardStops
        // A gap means the app was asleep: nothing was watched.
        guard elapsed > 0, elapsed <= 10, let speed = scene.speedKph else { return }

        func hold(_ timer: inout Double, while condition: Bool) { timer = condition ? timer + elapsed : 0 }
        hold(&stoppedFor, while: speed < 2)
        hold(&fastFor, while: speed >= 95)
        hold(&climbFor, while: speed > 20 && (scene.gradePercent ?? 0) >= 4)
        hold(&dropFor, while: speed > 20 && (scene.gradePercent ?? 0) <= -4)
        hold(&recoverFor, while: dropFor > 0 && (scene.packKW ?? 0) <= -5)

        if stoppedFor >= 180 {
            // Parked, which says nothing about the traffic.
            pace = nil
            pacedFor = 0
            inJam = false
            return
        }
        pace = pace.map { $0 + (speed - $0) * (1 - exp(-elapsed / 120)) } ?? speed
        pacedFor += elapsed
        guard let pace, pacedFor >= 180 else { return }
        if pace < 18, stoppedFor < 90 {
            inJam = true
            metTraffic = true
        } else if inJam, pace > 45 {
            inJam = false
            jamEndedAt = now
        }
    }

    // MARK: Moments

    /// What is true right now, most useful first.
    private func events(_ scene: Scene, at now: Date) -> [String] {
        var keys: [String] = []
        func add(_ key: String, if condition: Bool) { if condition { keys.append(key) } }
        func passing(_ level: Double?, from first: Double?, _ marks: [Int], _ name: String) {
            guard let level, let first else { return }
            for mark in marks {
                add("\(name).\(mark)", if: first > Double(mark) + 0.5 && level <= Double(mark) && level > Double(mark) - 1.5)
            }
        }
        let progress = scene.totalSeconds > 0 ? 1 - scene.secondsLeft / scene.totalSeconds : 0
        let minutesLeft = scene.secondsLeft / 60
        let miles = scene.metersDone / 1_609.344

        add("tight", if: scene.isTight)
        passing(scene.chargePercent, from: firstCharge, Moment.charge, "charge")
        passing(scene.fuelPercent, from: firstFuel, Moment.fuel, "fuel")
        add("twoHours", if: scene.drivingSeconds >= 7_200)
        add("longLight", if: (45..<120).contains(stoppedFor))
        add("movingAgain", if: jamEndedAt.map { now.timeIntervalSince($0) <= 120 } ?? false)
        add("traffic", if: inJam)
        add("almostThere", if: scene.totalSeconds >= 900 && (1.5...4).contains(minutesLeft))
        add("halfway", if: scene.totalSeconds >= 900 && (0.5..<0.55).contains(progress))
        add("longWay", if: scene.totalSeconds >= 3_600 && progress < 0.1)
        for mark in Moment.minutesLeft {
            // Not as the trip begins, when the map has just said it.
            add("minutesLeft.\(mark)", if: progress > 0.15 && minutesLeft <= Double(mark) && minutesLeft > Double(mark) - 1)
        }
        for mark in Moment.milesDone {
            add("milesDone.\(mark)", if: scene.saysMiles && miles >= Double(mark) && miles < Double(mark) + 1.5)
        }
        add("rain", if: scene.isRaining)
        add("downhillCharging", if: recoverFor >= 8)
        add("downhill", if: dropFor >= 15)
        add("uphill", if: climbFor >= 15)
        if scene.drivingSeconds >= 480, let score = scene.score {
            add("rough", if: score < 50)
            add("smooth", if: score >= 85)
        }
        add("hourIn", if: (3_600..<4_200).contains(scene.drivingSeconds))
        add("hot", if: (scene.outsideC ?? 20) >= 32)
        add("cold", if: (scene.outsideC ?? 20) <= 7)
        add("windy", if: (scene.windMps ?? 0) >= 9)
        add("highway", if: fastFor >= 180)
        return keys
    }

    /// For a quiet stretch: the day itself, turn about with stories.
    private func pastimes(at now: Date) -> [String] {
        let today = Self.day(now, calendar)
        let filler = storiesSinceAside >= 2 ? ["aside", "story"] : ["story", "aside"]
        let usable = lastIdleKey == "aside" ? filler.filter { $0 != "aside" } : filler
        let wasFiller = lastIdleKey == "story" || lastIdleKey == "aside"
        return wasFiller || lastIdleKey == nil ? today + usable : usable + today
    }

    static func day(_ now: Date, _ calendar: Calendar) -> [String] {
        let date = calendar.dateComponents([.month, .day, .hour, .weekday, .weekdayOrdinal], from: now)
        var keys: [String] = []
        switch (date.month ?? 0, date.day ?? 0) {
        case (12, 24): keys += ["nochebuena", "christmas"]
        case (12, 18...25): keys.append("christmas")
        case (12, 31), (1, 1): keys.append("newYear")
        case (7, 4): keys.append("july4")
        case (10, 31): keys.append("halloween")
        case (11, _) where date.weekday == 5 && date.weekdayOrdinal == 4: keys.append("thanksgiving")
        default: break
        }
        switch date.hour ?? 0 {
        case 7..<10: keys.append("morning")
        case 11..<13: keys.append("lunch")
        case 14..<17: keys.append("afternoon")
        case 17..<21: keys.append("evening")
        case 21..., 0..<5: keys.append("night")
        default: break
        }
        if date.weekday == 1 || date.weekday == 7 { keys.append("weekend") }
        return keys
    }

    // MARK: Arriving

    public struct Trip: Equatable, Sendable {
        public var seconds: Double
        public var score: Double?
        public var isHome: Bool
        public var metTraffic: Bool

        public init(seconds: Double, score: Double?, isHome: Bool, metTraffic: Bool) {
            self.seconds = seconds
            self.score = score
            self.isHome = isHome
            self.metTraffic = metTraffic
        }
    }

    /// The sign-offs that fit this trip. The app takes them in turn.
    public static func signOffs(for trip: Trip, at now: Date, calendar: Calendar = .current) -> [String] {
        var keys: [String] = []
        if trip.isHome { keys.append("arrivalHome") }
        if let score = trip.score, trip.seconds >= 480 { keys.append("score.\(DriveSkillTier.tier(for: score).rawValue)") }
        if trip.seconds < 600 { keys.append("arrivalQuick") }
        if trip.seconds >= 3_600 { keys.append("arrivalLong") }
        if trip.metTraffic { keys.append("arrivalTraffic") }
        if day(now, calendar).contains("night") { keys.append("arrivalNight") }
        return keys + ["arrival"]
    }
}
