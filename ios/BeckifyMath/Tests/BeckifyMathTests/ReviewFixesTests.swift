import XCTest
@testable import BeckifyMath

/// A tab the user has left still receives scene-phase changes, so returning
/// to the app must not restart the microphone or GPS behind a hidden screen.
final class ScreenActivityGateTests: XCTestCase {
    func testReturningToTheAppDoesNotStartAHiddenScreen() {
        var gate = ScreenActivityGate()
        XCTAssertEqual(gate.appeared(), .start)
        XCTAssertEqual(gate.disappeared(), .stop)
        XCTAssertNil(gate.enteredBackground())
        XCTAssertNil(gate.becameActive())
        XCTAssertEqual(gate.appeared(), .start)
    }

    func testVisibleScreenStopsInBackgroundAndRestartsOnce() {
        var gate = ScreenActivityGate()
        XCTAssertNil(gate.becameActive())
        XCTAssertEqual(gate.appeared(), .start)
        XCTAssertNil(gate.becameActive())
        XCTAssertEqual(gate.enteredBackground(), .stop)
        XCTAssertEqual(gate.becameActive(), .start)
    }
}

final class OBDReconnectPolicyTests: XCTestCase {
    func testKeepsRetryingAnInvoluntaryDropWithBackoff() {
        var policy = OBDReconnectPolicy()
        XCTAssertEqual((0..<8).map { _ in policy.delayAfterDrop() }, [0, 1, 2, 4, 8, 16, 30, 30])
    }

    func testLiveDataResetsTheBackoff() {
        var policy = OBDReconnectPolicy()
        for _ in 0..<5 { _ = policy.delayAfterDrop() }
        policy.wentLive()
        XCTAssertEqual(policy.delayAfterDrop(), 0)
    }

    func testDriverDisconnectBlocksReconnectUntilTheyConnectAgain() {
        var policy = OBDReconnectPolicy()
        policy.driverDisconnected()
        XCTAssertNil(policy.delayAfterDrop())
        XCTAssertFalse(policy.allowsRestore)
        policy.driverConnected()
        XCTAssertTrue(policy.allowsRestore)
        XCTAssertEqual(policy.delayAfterDrop(), 0)
    }
}

final class OBDReplyReviewTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    /// The port stays powered with the ignition off and answers NO DATA, so
    /// waiting for timeouts alone left the link saying "Live".
    func testLinkGoesQuietWhenReadingsStop() {
        XCTAssertFalse(OBDLinkHealth.isQuiet(lastReadingAt: nil, now: now))
        XCTAssertFalse(OBDLinkHealth.isQuiet(lastReadingAt: now.addingTimeInterval(-20), now: now))
        XCTAssertTrue(OBDLinkHealth.isQuiet(lastReadingAt: now.addingTimeInterval(-21), now: now))
    }

    func testLateReplyIsRecognisedSoLaterRepliesStayMatched() {
        XCTAssertTrue(OBDDecode.isLateReply("410D3C\r", for: "010C"))
        XCTAssertTrue(OBDDecode.isLateReply("62833480", for: "22434F"))
        XCTAssertTrue(OBDDecode.isLateReply("410D3C", for: "228334"))
        XCTAssertFalse(OBDDecode.isLateReply("410C0C80", for: "010C"))
        XCTAssertFalse(OBDDecode.isLateReply("7E8 03 41 05 50", for: "0105"))
        XCTAssertFalse(OBDDecode.isLateReply("NO DATA", for: "010C"))
        XCTAssertFalse(OBDDecode.isLateReply("SEARCHING...", for: "010C"))
        XCTAssertFalse(OBDDecode.isLateReply("ELM327 v1.5", for: "ATZ"))
        // Refused by the car: 7F, service, reason.
        XCTAssertFalse(OBDDecode.isLateReply("7F2231", for: "228334"))
    }

    /// Several controllers answer 0100. Taking only the first dropped every
    /// gauge the engine controller supports when another one answered first.
    func testSupportMasksFromEveryControllerAreCombined() {
        let reply = "410080000001\r41000018A000\r"
        XCTAssertEqual(OBDDecode.interpret(command: "0100", reply: reply),
                       .support(block: 0, data: [0x80, 0x18, 0xA0, 0x01]))
    }

    func testBlockThatWasAdvertisedButNotReadStaysAllowed() {
        var map = OBDSupportMap()
        // 0x0D and the 0x21–0x40 block exist; 0120 was never answered.
        map.record(block: 0x00, data: [0x00, 0x08, 0x00, 0x01])
        XCTAssertTrue(map.allows(0x0D))
        XCTAssertFalse(map.allows(0x0C))
        XCTAssertTrue(map.allows(0x2F))
        // No further block advertised: nothing above 0x20 exists.
        var short = OBDSupportMap()
        short.record(block: 0x00, data: [0x00, 0x08, 0x00, 0x00])
        XCTAssertFalse(short.allows(0x2F))
        XCTAssertFalse(short.allows(0x42))
    }
}

final class NavAnnounceDistanceTests: XCTestCase {
    /// Second leg is `length` meters, so its turn is first announced from there.
    private func engine(secondLeg length: Double) -> (NavigationEngine, (Double) -> NavCoordinate) {
        let perMeter = 1.0 / 111_194.9
        func at(_ meters: Double) -> NavCoordinate { NavCoordinate(latitude: meters * perMeter, longitude: 0) }
        let plan = NavRoutePlan(
            points: [at(0), at(500), at(500 + length), at(3_000)],
            steps: [
                NavRouteStep(instructions: "Start", distanceMeters: 500),
                NavRouteStep(instructions: "First", distanceMeters: length),
                NavRouteStep(instructions: "Second", distanceMeters: 2_500 - length),
                NavRouteStep(instructions: "Arrive", distanceMeters: 0),
            ],
            expectedTravelTime: 300
        )
        return (NavigationEngine(route: plan), at)
    }

    func testShortLegIsAnnouncedAtItsRealDistance() {
        var (engine, at) = engine(secondLeg: 170)
        _ = engine.update(coordinate: at(470))
        // 165 m out: "in 500 feet", not the 400 m band's "in 0.2 miles".
        XCTAssertEqual(engine.update(coordinate: at(505)), [.announce(stepIndex: 2, bandMeters: 150)])
        // Already said, so crossing 150 m stays silent.
        XCTAssertEqual(engine.update(coordinate: at(525)), [])
    }

    func testDistanceNearerTheWiderBandKeepsBothNotices() {
        var (engine, at) = engine(secondLeg: 350)
        _ = engine.update(coordinate: at(470))
        XCTAssertEqual(engine.update(coordinate: at(505)), [.announce(stepIndex: 2, bandMeters: 400)])
        XCTAssertEqual(engine.update(coordinate: at(705)), [.announce(stepIndex: 2, bandMeters: 150)])
    }
}

final class SalvagedListTests: XCTestCase {
    private enum Tool: String, Codable { case ohmsLaw, voltageDrop }
    private struct Job: Codable, Equatable { var name: String; var tool: Tool; var at: Date }

    func testOneUnreadableEntryDoesNotLoseTheRest() throws {
        let kept = [Job(name: "A", tool: .ohmsLaw, at: Date(timeIntervalSinceReferenceDate: 780_000_000.123)),
                    Job(name: "B", tool: .voltageDrop, at: Date(timeIntervalSinceReferenceDate: 1))]
        var rows = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(kept)) as? [Any])
        rows.insert(["name": "Old", "tool": "lookCheck", "at": 5], at: 1)
        let data = try JSONSerialization.data(withJSONObject: rows)
        XCTAssertThrowsError(try JSONDecoder().decode([Job].self, from: data))
        let list = SalvagedList<Job>(data: data)
        XCTAssertEqual(list.items, kept)
        XCTAssertTrue(list.lostEntries)
    }

    func testIntactAndCorruptData() throws {
        let intact = SalvagedList<Job>(data: Data("[]".utf8))
        XCTAssertEqual(intact.items, [])
        XCTAssertFalse(intact.lostEntries)
        let corrupt = SalvagedList<Job>(data: Data("not json".utf8))
        XCTAssertEqual(corrupt.items, [])
        XCTAssertTrue(corrupt.lostEntries)
    }
}
