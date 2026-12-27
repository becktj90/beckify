@testable import BeckifyMath
import XCTest

final class CoDriverTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    /// A plain Tuesday at 3:15 pm in October unless told otherwise.
    private func date(_ month: Int = 10, _ day: Int = 13, _ hour: Int = 15, _ minute: Int = 15) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    /// An unremarkable stretch: nothing about it is worth a comment by itself.
    private func scene(_ change: (inout CoDriver.Scene) -> Void = { _ in }) -> CoDriver.Scene {
        var scene = CoDriver.Scene(speedKph: 70, secondsLeft: 1_600, totalSeconds: 3_000, metersDone: 9_000)
        change(&scene)
        return scene
    }

    private func pack(_ lines: [String: [Double]]) -> NavVoicePack {
        NavVoicePack(id: "t", name: "T", language: "en", fragments: [:], lines: lines.mapValues { seconds in
            seconds.enumerated().map { .init(file: "\($0.offset)", text: "", seconds: $0.element) }
        })
    }

    /// Drives the same scene for a while and lists what gets said, by moment.
    private func ride(
        _ level: CoDriver.Chattiness = .plenty, seconds: Int = 900, from start: Date? = nil, lines: [String: [Double]]? = nil,
        _ scene: (Int) -> CoDriver.Scene
    ) -> [(at: Int, key: String)] {
        var driver = CoDriver(calendar: calendar)
        let pack = pack(lines ?? Dictionary(uniqueKeysWithValues: CoDriver.Moment.allKeys.map { ($0, [5]) }))
        let start = start ?? date()
        return (0..<seconds).compactMap { second in
            driver.remark(on: scene(second), at: start.addingTimeInterval(Double(second)), level: level, pack: pack)
                .map { (second, $0.key) }
        }
    }

    private func keys(_ change: @escaping (inout CoDriver.Scene) -> Void, at date: Date? = nil) -> Set<String> {
        Set(ride(from: date) { _ in self.scene(change) }.map(\.key))
    }

    // MARK: When to speak

    func testSaysNothingWhenOff() {
        XCTAssertTrue(ride(.off) { _ in scene { $0.outsideC = 40 } }.isEmpty)
    }

    func testLeavesTimeAfterSettingOffAndBetweenRemarks() {
        for (level, gap) in [(CoDriver.Chattiness.some, 240), (.plenty, 90)] {
            let said = ride(level, seconds: 3_000) { _ in scene { $0.outsideC = 40; $0.windMps = 15 } }
            XCTAssertGreaterThanOrEqual(said.first?.at ?? 0, 40, "not on top of the departure")
            XCTAssertGreaterThan(said.count, 3)
            for (one, next) in zip(said, said.dropFirst()) { XCTAssertGreaterThanOrEqual(next.at - one.at, gap) }
        }
        XCTAssertGreaterThan(ride(.plenty, seconds: 3_000) { _ in scene() }.count, ride(.some, seconds: 3_000) { _ in scene() }.count)
    }

    /// Directions come first: a line starts only if it ends before the next one.
    func testNeverStartsALineThatWouldRunIntoAPrompt() {
        XCTAssertTrue(ride { _ in scene { $0.secondsUntilPrompt = 6 } }.isEmpty, "a 5 s line needs some margin")
        XCTAssertFalse(ride { _ in scene { $0.secondsUntilPrompt = 12 } }.isEmpty)
        // Too long for the gap, but another line about the same thing fits.
        let said = ride(lines: ["hot": [20, 4]]) { _ in scene { $0.outsideC = 40; $0.secondsUntilPrompt = 12 } }
        XCTAssertEqual(said.map(\.key), ["hot"])
    }

    func testStaysQuietWhileTheDriverIsBusy() {
        XCTAssertTrue(ride { _ in scene { $0.isBusy = true } }.isEmpty)
    }

    func testAnythingElseSpokenResetsTheWait() {
        var driver = CoDriver(calendar: calendar)
        let pack = pack(["story": [5, 5, 5]])
        let start = date()
        for second in 0..<1_200 {
            let now = start.addingTimeInterval(Double(second))
            if second % 20 == 0 { driver.promptSpoken(at: now) }
            XCTAssertNil(driver.remark(on: scene(), at: now, level: .plenty, pack: pack).map(\.key), "\(second)")
        }
    }

    // MARK: What to say

    func testSaysEachThingOnceExceptStories() {
        let said = ride(seconds: 7_200) { _ in scene { $0.outsideC = 40 } }.map(\.key)
        XCTAssertEqual(said.filter { $0 == "hot" }.count, 1)
        XCTAssertGreaterThan(said.filter { $0 == "story" }.count, 3)
        XCTAssertFalse(zip(said, said.dropFirst()).contains { $0 == "aside" && $1 == "aside" })
    }

    func testPlaysEveryAlternateBeforeRepeatingOne() {
        var driver = CoDriver(calendar: calendar)
        let pack = pack(["story": [5, 6, 7]])
        var files: [String] = []
        for second in 0..<6_000 {
            if let said = driver.remark(on: scene(), at: date().addingTimeInterval(Double(second)), level: .plenty, pack: pack) {
                files.append(said.line.file)
            }
        }
        XCTAssertEqual(Set(files.prefix(3)).count, 3)
        XCTAssertEqual(files.prefix(3), files.dropFirst(3).prefix(3))
        // The next drive carries on where this one stopped.
        var next = CoDriver(calendar: calendar, heard: driver.heard)
        var first: CoDriver.Remark?
        for second in 0..<600 where first == nil {
            first = next.remark(on: scene(), at: date().addingTimeInterval(Double(second)), level: .plenty, pack: pack)
        }
        XCTAssertEqual(first?.line.file, files[files.count % 3])
    }

    func testWeatherNeedsAReading() {
        XCTAssertTrue(keys({ $0.outsideC = 35 }).contains("hot"))
        XCTAssertTrue(keys({ $0.outsideC = 3 }).contains("cold"))
        XCTAssertTrue(keys({ $0.windMps = 12 }).contains("windy"))
        XCTAssertTrue(keys({ $0.isRaining = true }).contains("rain"))
        let mild = keys({ $0.outsideC = 20; $0.windMps = 3; $0.isRaining = false })
        XCTAssertTrue(mild.isDisjoint(with: ["hot", "cold", "windy", "rain"]))
        XCTAssertTrue(keys({ _ in }).isDisjoint(with: ["hot", "cold", "windy", "rain"]))
    }

    func testTimeOfDayAndWeek() {
        let day: [(Date, String)] = [
            (date(10, 13, 8), "morning"), (date(10, 13, 12), "lunch"), (date(10, 13, 15), "afternoon"),
            (date(10, 13, 18), "evening"), (date(10, 13, 23), "night"), (date(10, 13, 2), "night"),
        ]
        for (at, key) in day {
            let said = keys({ _ in }, at: at)
            XCTAssertTrue(said.contains(key), "\(key) \(said)")
            XCTAssertEqual(said.intersection(["morning", "lunch", "afternoon", "evening", "night"]).count, 1, key)
        }
        XCTAssertTrue(keys({ _ in }, at: date(10, 17)).contains("weekend"))
        XCTAssertFalse(keys({ _ in }).contains("weekend"))
    }

    func testHolidays() {
        let days: [(Date, String)] = [
            (date(12, 22), "christmas"), (date(12, 24), "nochebuena"), (date(12, 31), "newYear"), (date(1, 1), "newYear"),
            (date(7, 4), "july4"), (date(10, 31), "halloween"), (date(11, 26), "thanksgiving"),
        ]
        for (at, key) in days { XCTAssertTrue(keys({ _ in }, at: at).contains(key), key) }
        for at in [date(12, 27), date(7, 5), date(11, 19), date(10, 13)] {
            XCTAssertTrue(keys({ _ in }, at: at).isDisjoint(with: days.map(\.1)), "\(at)")
        }
    }

    func testProgressThroughALongEnoughTrip() {
        let trip: (Int) -> CoDriver.Scene = { second in
            self.scene { $0.secondsLeft = Double(2_400 - second); $0.totalSeconds = 2_400 }
        }
        let said = ride(seconds: 2_399, trip)
        for key in ["minutesLeft.30", "halfway", "minutesLeft.10", "almostThere"] {
            XCTAssertTrue(said.contains { $0.key == key }, "\(key) \(said)")
        }
        for (at, key) in said {
            let left = Double(2_400 - at) / 60
            if key == "halfway" { XCTAssertEqual(left, 20, accuracy: 2.5) }
            if key.hasPrefix("minutesLeft."), let minutes = Double(key.dropFirst(12)) { XCTAssertEqual(left, minutes, accuracy: 1) }
            if key == "almostThere" { XCTAssertLessThanOrEqual(left, 4) }
        }
        XCTAssertFalse(said.contains { $0.key == "longWay" })
        let short = ride(seconds: 420) { second in self.scene { $0.secondsLeft = Double(420 - second); $0.totalSeconds = 420 } }
        XCTAssertFalse(short.contains { $0.key == "halfway" || $0.key == "almostThere" }, "seven minutes is not a journey")
        XCTAssertTrue(ride { second in self.scene { $0.secondsLeft = Double(9_000 - second); $0.totalSeconds = 9_000 } }.contains { $0.key == "longWay" })
    }

    /// The number is only said as the trip passes it.
    func testMilesAndTimeOnTheRoad() {
        func driven(_ miles: Double, metric: Bool = false) -> Set<String> {
            keys { $0.metersDone = miles * 1_609.344; $0.saysMiles = !metric }
        }
        XCTAssertTrue(driven(50.4).contains("milesDone.50"))
        XCTAssertFalse(driven(53).contains("milesDone.50"))
        XCTAssertFalse(driven(49).contains("milesDone.50"))
        XCTAssertFalse(driven(50.4, metric: true).contains("milesDone.50"))
        XCTAssertTrue(keys({ $0.drivingSeconds = 3_650 }).contains("hourIn"))
        XCTAssertFalse(keys({ $0.drivingSeconds = 5_000 }).contains("hourIn"))
        XCTAssertTrue(keys({ $0.drivingSeconds = 7_300 }).contains("twoHours"))
        XCTAssertTrue(keys({ $0.drivingSeconds = 9_000 }).contains("twoHours"), "still worth saying late")
    }

    func testChargeAndFuelAsTheyFall() {
        func falling(_ from: Double, _ to: Double, fuel: Bool = false) -> [String] {
            ride { second in
                self.scene {
                    let level = max(to, from - Double(second) / 60)
                    if fuel { $0.fuelPercent = level } else { $0.chargePercent = level }
                }
            }.map(\.key)
        }
        XCTAssertTrue(falling(52, 45).contains("charge.50"))
        XCTAssertFalse(falling(50, 50).contains("charge.50"), "it set off at fifty")
        XCTAssertTrue(falling(12, 5).contains("charge.10"))
        XCTAssertTrue(falling(27, 20, fuel: true).contains("fuel.25"))
        XCTAssertFalse(falling(27, 20, fuel: true).contains("charge.20"))
        XCTAssertFalse(falling(27, 20, fuel: true).contains("fuel.20"))
    }

    func testATightTripIsMentionedFirst() {
        XCTAssertEqual(ride { _ in scene { $0.isTight = true; $0.outsideC = 40; $0.drivingSeconds = 7_300 } }.first?.key, "tight")
    }

    // MARK: How the drive is going

    func testTrafficAndItsEnd() {
        let said = ride(seconds: 1_500) { second in
            self.scene { $0.speedKph = second < 700 ? (second % 60 < 25 ? 0 : 14) : 95 }
        }
        XCTAssertTrue(said.contains { $0.key == "traffic" && $0.at >= 180 && $0.at < 700 }, "\(said)")
        XCTAssertTrue(said.contains { $0.key == "movingAgain" && $0.at > 700 && $0.at < 1_000 }, "\(said)")
        XCTAssertFalse(ride { _ in scene() }.contains { $0.key == "traffic" || $0.key == "movingAgain" })
    }

    func testALongLight() {
        let said = ride(seconds: 400) { second in self.scene { $0.speedKph = (200..<290).contains(second) ? 0 : 50 } }
        let light = said.first { $0.key == "longLight" }
        XCTAssertTrue((244..<290).contains(light?.at ?? 0), "\(said)")
        // Parked for a while is not a light.
        let parked = ride(seconds: 900) { second in self.scene { $0.speedKph = second > 60 ? 0 : 50; $0.isBusy = second < 400 } }
        XCTAssertFalse(parked.contains { $0.key == "longLight" })
    }

    func testDrivingStyle() {
        XCTAssertTrue(keys({ $0.score = 92; $0.drivingSeconds = 700 }).contains("smooth"))
        XCTAssertTrue(keys({ $0.score = 40; $0.drivingSeconds = 700 }).contains("rough"))
        XCTAssertTrue(keys({ $0.score = 70; $0.drivingSeconds = 700 }).isDisjoint(with: ["smooth", "rough"]))
        XCTAssertFalse(keys({ $0.score = 92; $0.drivingSeconds = 100 }).contains("smooth"), "too soon to tell")
    }

    func testAHardStopIsAnsweredOnceThingsSettle() {
        let said = ride(seconds: 600) { second in self.scene { $0.hardStops = second < 300 ? 2 : 3 } }
        let answer = said.first { $0.key == "hardStop" }
        XCTAssertTrue((308...340).contains(answer?.at ?? 0), "\(said)")
        XCTAssertFalse(ride { _ in scene { $0.hardStops = 4 } }.contains { $0.key == "hardStop" }, "those happened before")
    }

    func testRoadUnderfoot() {
        XCTAssertTrue(keys({ $0.speedKph = 110 }).contains("highway"))
        XCTAssertFalse(keys({ $0.speedKph = 70 }).contains("highway"))
        XCTAssertTrue(keys({ $0.gradePercent = 6 }).contains("uphill"))
        XCTAssertTrue(keys({ $0.gradePercent = -6 }).contains("downhill"))
        let recovering = keys({ $0.gradePercent = -6; $0.packKW = -14 })
        XCTAssertTrue(recovering.contains("downhillCharging"))
        // One bump in the reading is not a hill.
        XCTAssertFalse(ride { second in self.scene { $0.gradePercent = second % 30 == 0 ? 8 : 0 } }.contains { $0.key == "uphill" })
    }

    // MARK: Arriving

    func testSignOffFitsTheTrip() {
        func options(_ change: (inout CoDriver.Trip) -> Void) -> [String] {
            var trip = CoDriver.Trip(seconds: 1_500, score: nil, isHome: false, metTraffic: false)
            change(&trip)
            return CoDriver.signOffs(for: trip, at: date(), calendar: calendar)
        }
        XCTAssertEqual(options { _ in }, ["arrival"])
        XCTAssertEqual(options { $0.isHome = true }.first, "arrivalHome")
        XCTAssertTrue(options { $0.seconds = 300 }.contains("arrivalQuick"))
        XCTAssertTrue(options { $0.seconds = 5_000 }.contains("arrivalLong"))
        XCTAssertTrue(options { $0.metTraffic = true }.contains("arrivalTraffic"))
        XCTAssertTrue(options { $0.score = 96 }.contains("score.95"))
        XCTAssertTrue(options { $0.score = 5 }.contains("score.0"))
        XCTAssertFalse(options { $0.score = 96; $0.seconds = 200 }.contains("score.95"), "too short to judge")
        XCTAssertTrue(CoDriver.signOffs(for: .init(seconds: 1_500, score: nil, isHome: false, metTraffic: false), at: date(10, 13, 23), calendar: calendar).contains("arrivalNight"))
    }
}
