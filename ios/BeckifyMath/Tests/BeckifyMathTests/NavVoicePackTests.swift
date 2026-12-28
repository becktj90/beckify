import XCTest
@testable import BeckifyMath

final class NavVoicePackTests: XCTestCase {
    /// The pack that ships, read from the app's own folder.
    private static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Beckify/Drive/VoicePacks/ray-delgado")

    private func ray() throws -> NavVoicePack {
        try JSONDecoder().decode(NavVoicePack.self, from: Data(contentsOf: Self.folder.appendingPathComponent("pack.json")))
    }

    /// The same recordings, in a pack that hands street names to the system voice.
    private func naming() throws -> NavVoicePack {
        var pack = try ray()
        pack.speaksStreetNames = true
        return pack
    }

    private func said(_ announcement: NavAnnouncement, _ pack: NavVoicePack, variation: Int = 0) -> [String]? {
        NavVoicePlanner.pieces(for: announcement, pack: pack, variation: variation)?.map {
            switch $0 {
            case .clip(let file): return file.replacingOccurrences(of: ".m4a", with: "")
            case .speech(let text): return "“\(text)”"
            }
        }
    }

    private func advance(_ instruction: String, _ meters: Double = 150, _ unit: DriveSpeedUnit = .mph) -> NavAnnouncement {
        .maneuver(instruction: instruction, distance: NavSpokenDistance(meters: meters, speedUnit: unit))
    }

    func testShippedPackIsCompleteAndMatchesItsFiles() throws {
        let pack = try ray()
        XCTAssertEqual(pack.formatVersion, NavVoicePack.supportedFormat)
        let onDisk = try FileManager.default.contentsOfDirectory(atPath: Self.folder.path).filter { $0.hasSuffix(".m4a") }
        XCTAssertEqual(Set(onDisk), pack.files)
        for number in 0...1_000 {
            let words = try XCTUnwrap(NavVoicePlanner.numberPhrases(number))
            XCTAssertTrue(words.allSatisfy { pack.fragments[$0] != nil }, "\(number)")
        }
        for name in ["traffic", "airBad", "airClear", "pollen", "tunnel"] {
            XCTAssertGreaterThanOrEqual(pack.lines[name]?.count ?? 0, 1, name)
        }
        XCTAssertNotEqual(pack.fragments["fifteen"], pack.fragments["fifty"])
    }

    /// Whatever the co-driver decides to talk about, there is something to play.
    func testShippedPackHasARemarkForEveryMoment() throws {
        let pack = try ray()
        for key in CoDriver.Moment.allKeys {
            let lines = pack.lines[key] ?? []
            XCTAssertGreaterThanOrEqual(lines.count, 2, key)
            // Without a length the co-driver can't tell whether it fits before the next turn.
            XCTAssertTrue(lines.allSatisfy { (1...30).contains($0.seconds ?? 0) }, key)
        }
        XCTAssertGreaterThanOrEqual(pack.lines["story"]?.count ?? 0, 50)
        let texts = pack.lines.values.flatMap { $0 }.map(\.text)
        XCTAssertEqual(texts.count, Set(texts).count, "the same words twice")
    }

    func testShippedPackHasEverySignOff() throws {
        let pack = try ray()
        var keys: Set<String> = []
        for hours in 0..<24 {
            for minutes in [5.0, 30, 120] {
                for score in [nil, 0, 10, 25, 35, 45, 55, 65, 75, 85, 95, 100] as [Double?] {
                    for flag in [false, true] {
                        let trip = CoDriver.Trip(seconds: minutes * 60, score: score, isHome: flag, metTraffic: flag)
                        keys.formUnion(CoDriver.signOffs(for: trip, at: Date(timeIntervalSince1970: Double(hours) * 3_600)))
                    }
                }
            }
        }
        XCTAssertGreaterThan(keys.count, 10)
        for key in keys { XCTAssertGreaterThanOrEqual(pack.lines[key]?.count ?? 0, 2, key) }
    }

    /// Every band guidance announces is one recording, in both unit systems.
    func testEveryBandHasItsOwnRecording() throws {
        let pack = try ray()
        let expected: [DriveSpeedUnit: [String]] = [
            .mph: ["in-five-hundred-feet", "in-a-quarter-mile", "in-six-tenths-of-a-mile"],
            .kmh: ["in-one-hundred-fifty-meters", "in-four-hundred-meters", "in-one-kilometer"],
        ]
        for (unit, clips) in expected {
            for (band, clip) in zip(NavigationEngine.announceBandsMeters, clips) {
                XCTAssertEqual(said(advance("Turn left", band, unit), pack), [clip, "turn-left"])
            }
        }
    }

    func testStreetNameFollowsTheRecordingUntilTheTurnItself() throws {
        let pack = try naming()
        XCTAssertEqual(said(advance("Turn left onto S Patrick Dr"), pack),
                       ["in-five-hundred-feet", "turn-left", "onto", "“S Patrick Dr”"])
        XCTAssertEqual(said(.maneuver(instruction: "Turn left onto S Patrick Dr", distance: nil), pack), ["turn-left"])
        var quiet = pack
        quiet.speaksStreetNames = false
        XCTAssertEqual(said(advance("Turn left onto S Patrick Dr"), quiet), ["in-five-hundred-feet", "turn-left"])
    }

    func testManeuverWordings() throws {
        let pack = try naming()
        let now: [String: [String]] = [
            "Turn right onto Main St": ["turn-right"],
            "Slight left onto Oak Ave": ["turn-slightly-left"],
            "Bear right": ["turn-slightly-right"],
            "Sharp right onto 5th St": ["make-a-sharp-right"],
            "Keep left at the fork": ["keep-left"],
            "Merge onto I-95 S": ["merge"],
            "Take the exit onto FL-404": ["take-the-exit"],
            "Take exit 42 toward Rockledge": ["take-exit", "forty", "two"],
            "Take exit 201 onto FL-520": ["take-exit", "two-hundred", "one"],
            "Take exit 24A-B onto I-10": ["take-exit", "“24A-B”"],
            "At the roundabout, take the 2nd exit onto Pineda Cswy": ["at-the-roundabout-take-the-second-exit"],
            "Make a U-turn": ["make-a-u-turn"],
            "Head northeast on Palm Bay Rd": ["head-northeast"],
        ]
        for (instruction, clips) in now {
            XCTAssertEqual(said(.maneuver(instruction: instruction, distance: nil), pack), clips, instruction)
        }
    }

    /// Anything not fully understood goes to the system voice whole.
    func testFallsBackRatherThanDropWords() throws {
        let pack = try naming()
        for instruction in ["Proceed to the route", "Take the ferry", "Turn left, then turn right", "Turn leftward",
                            "Keep right to take exit 9", "At the roundabout, take the 5th exit", "Gira a la izquierda", "", "Take exit"] {
            XCTAssertNil(said(.maneuver(instruction: instruction, distance: nil), pack), instruction)
        }
        XCTAssertEqual(said(advance("Turn left, then turn right"), pack)?.last, "“then turn right”")
        XCTAssertNil(said(advance("Turn left", 2_400), pack), "1.5 miles has no recording")
        for file in ["turn left", "in five hundred feet"] {
            var missing = pack
            missing.fragments[file] = nil
            let result = said(advance("Turn left"), missing)
            if file == "turn left" { XCTAssertNil(result) } else { XCTAssertEqual(result, ["in", "five-hundred", "feet", "turn-left"]) }
        }
        var noLines = pack
        noLines.lines = [:]
        XCTAssertNil(said(.departure(instruction: nil), noLines))
        XCTAssertNil(said(.offRoute, noLines))
        XCTAssertEqual(said(.arrival(instruction: nil), noLines), ["you-have-arrived"])
    }

    func testArrivalTakesASignOffThatFitsTheTrip() throws {
        var pack = try ray()
        pack.lines["arrival"] = [.init(file: "there", text: "There you are.")]
        pack.lines["arrivalHome"] = [.init(file: "home-1", text: "Home."), .init(file: "home-2", text: "Home safe.")]
        let home = NavAnnouncement.arrival(instruction: nil, signOff: "arrivalHome")
        XCTAssertEqual(said(home, pack), ["you-have-arrived", "home-1"])
        XCTAssertEqual(said(home, pack, variation: 1), ["you-have-arrived", "home-2"])
        XCTAssertEqual(NavVoicePlanner.lineKey(for: home, pack: pack), "arrivalHome")
        // A pack without that line still signs off.
        pack.lines["arrivalHome"] = nil
        XCTAssertEqual(said(home, pack), ["you-have-arrived", "there"])
        XCTAssertEqual(NavVoicePlanner.lineKey(for: home, pack: pack), "arrival")
    }

    func testRepeatedReroutesHaveTheirOwnLines() throws {
        var pack = try ray()
        pack.lines["offRoute"] = [.init(file: "missed", text: "Missed it.")]
        pack.lines["offRouteAgain"] = nil
        XCTAssertEqual(said(.offRouteAgain, pack), ["missed"], "falls back to the usual line")
        pack.lines["offRouteAgain"] = [.init(file: "again", text: "Again!")]
        XCTAssertEqual(said(.offRouteAgain, pack), ["again"])
        XCTAssertEqual(NavVoicePlanner.lineKey(for: .offRouteAgain, pack: pack), "offRouteAgain")
        XCTAssertEqual(NavVoicePlanner.lineKey(for: .departure(instruction: nil), pack: pack), "departure")
        XCTAssertEqual(NavVoicePlanner.lineKey(for: .air(.outdoorAir, tunnelAhead: false), pack: pack), "airBad")
        XCTAssertNil(NavVoicePlanner.lineKey(for: .maneuver(instruction: "Turn left", distance: nil), pack: pack))
    }

    func testFramingLinesRotateAndArrivalNamesTheSide() throws {
        let pack = try naming()
        let departure = NavAnnouncement.departure(instruction: nil)
        let count = try XCTUnwrap(pack.lines["departure"]?.count)
        let each = (0..<count).map { said(departure, pack, variation: $0) }
        XCTAssertGreaterThan(count, 1)
        XCTAssertEqual(Set(each).count, count)
        XCTAssertEqual(each.first, said(departure, pack, variation: count))
        XCTAssertEqual(said(.arrival(instruction: "The destination is on your left"), pack)?.first, "your-destination-is-on-the-left")
        XCTAssertEqual(said(.arrival(instruction: "Arrive at Melbourne Beach"), pack)?.first, "you-have-arrived")
        XCTAssertEqual(said(.arrival(instruction: nil), pack)?.count, 2)
        XCTAssertEqual(said(.departure(instruction: "Head east on Eau Gallie Blvd"), pack)?.suffix(2), ["head-east", "“on Eau Gallie Blvd”"])
    }

    func testAirLinesOnlyWhereTheySayTheSameThing() throws {
        let pack = try ray()
        for kind in [CabinAirSuggestion.Kind.outdoorAir, .freshAir, .pollen, .tunnel] {
            XCTAssertNotNil(said(.air(kind, tunnelAhead: true), pack), kind.rawValue)
        }
        XCTAssertNil(said(.air(.tunnel, tunnelAhead: false), pack))
        // The fresh-air recording alone drops the instruction, so the
        // plan ends with the system voice giving it.
        XCTAssertEqual(said(.air(.freshAir, tunnelAhead: true), pack)?.last, "\u{201C}If recirculating, switch to fresh air.\u{201D}")
        for kind in [CabinAirSuggestion.Kind.smoke, .traffic, .longRecirculation, .fogRisk, .hotCabin] {
            XCTAssertNil(said(.air(kind, tunnelAhead: false), pack), kind.rawValue)
        }
    }
}
