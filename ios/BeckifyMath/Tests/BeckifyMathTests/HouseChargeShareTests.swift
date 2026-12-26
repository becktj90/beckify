import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import BeckifyMath

/// No network: the transport is a closure and the key is a placeholder.
final class HouseChargeShareTests: XCTestCase {
    private let carTime = Date(timeIntervalSince1970: 1_798_300_000) // 2026-12-26T15:46:40Z
    private let key = HouseExplorerKey("test-placeholder")

    private func reading(_ percent: Double = 71.6, after seconds: TimeInterval = 0, range: Double? = nil) -> HouseChargeReading {
        HouseChargeReading(batteryPercent: percent, at: carTime.addingTimeInterval(seconds), rangeMiles: range)!
    }

    private func json(_ reading: HouseChargeReading) throws -> [String: Any] {
        let request = HouseChargeRequest.make(reading, key: key!)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
    }

    // MARK: Payload

    func testPayloadCarriesTheReadingTimeNotThePostTime() throws {
        let body = try json(reading(range: 183.7))
        XCTAssertEqual(body["at"] as? String, "2026-12-26T15:46:40Z")
        XCTAssertEqual(body["vehicle"] as? String, "bolt")
        XCTAssertEqual(body["batteryPct"] as? Int, 72)
        XCTAssertEqual(body["rangeMi"] as? Int, 184)
        XCTAssertEqual(Set(body.keys), ["vehicle", "batteryPct", "at", "rangeMi"])
    }

    func testUnknownRangeIsLeftOut() throws {
        XCTAssertEqual(Set(try json(reading()).keys), ["vehicle", "batteryPct", "at"])
    }

    func testRequestIsAnAuthorizedPostToHouseExplorer() {
        let request = HouseChargeRequest.make(reading(), key: key!)
        XCTAssertEqual(request.url?.absoluteString, "https://home.beckify.com/api/vehicles")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-placeholder")
        XCTAssertLessThanOrEqual(request.timeoutInterval, 10)
    }

    func testImpossibleChargeIsNotAReading() {
        XCTAssertNil(HouseChargeReading(batteryPercent: 100.6, at: carTime, rangeMiles: nil))
        XCTAssertNil(HouseChargeReading(batteryPercent: -1, at: carTime, rangeMiles: nil))
        XCTAssertNil(HouseChargeReading(batteryPercent: .nan, at: carTime, rangeMiles: nil))
    }

    func testOnlyABoltHasAReadingToShare() {
        var book = OBDReadingBook()
        book.write(.displayedSocPercent, value: 60, at: carTime)
        XCTAssertEqual(HouseChargeReading(profile: .boltEUV, book: book, rangeMiles: nil)?.at, carTime)
        XCTAssertNil(HouseChargeReading(profile: .teslaModelY, book: book, rangeMiles: nil))
        XCTAssertNil(HouseChargeReading(profile: .boltEV, book: OBDReadingBook(), rangeMiles: nil))
    }

    // MARK: Key

    func testMissingOrUnresolvedKeyIsNotConfigured() {
        XCTAssertNil(HouseExplorerKey(nil))
        XCTAssertNil(HouseExplorerKey("  "))
        XCTAssertNil(HouseExplorerKey("$(VEHICLE_INGEST_KEY)"))
        XCTAssertNil(HouseExplorerKey("two\nlines"))
    }

    func testKeyNeverPrints() {
        XCTAssertFalse("\(key!) \(String(reflecting: key!))".contains("test-placeholder"))
        var dumped = ""
        dump(key!, to: &dumped)
        XCTAssertFalse(dumped.contains("test-placeholder"))
    }

    // MARK: When to post

    func testUnconfiguredBuildNeverPosts() {
        var share = HouseChargeShare(isConfigured: false)
        XCTAssertNil(share.update(reading(), isLive: true, isEnabled: true, now: carTime))
        XCTAssertNil(share.update(reading(after: 90), isLive: false, isEnabled: true, now: carTime.addingTimeInterval(90)))
    }

    func testSettingOffNeverPosts() {
        var share = HouseChargeShare(isConfigured: true)
        XCTAssertNil(share.update(reading(), isLive: true, isEnabled: false, now: carTime))
        XCTAssertNil(share.update(reading(after: 90), isLive: false, isEnabled: false, now: carTime.addingTimeInterval(90)))
    }

    func testMidSessionPostsAreFifteenMinutesApart() {
        var share = HouseChargeShare(isConfigured: true)
        XCTAssertNotNil(share.update(reading(), isLive: true, isEnabled: true, now: carTime))
        XCTAssertNil(share.update(reading(after: 899), isLive: true, isEnabled: true, now: carTime.addingTimeInterval(899)))
        XCTAssertEqual(
            share.update(reading(after: 900), isLive: true, isEnabled: true, now: carTime.addingTimeInterval(900)),
            reading(after: 900)
        )
    }

    /// Disconnecting clears the session's book before anyone hears about it.
    func testEndOfSessionPostsTheLastReadingWithItsOwnTime() {
        var share = HouseChargeShare(isConfigured: true)
        _ = share.update(reading(80), isLive: true, isEnabled: true, now: carTime)
        _ = share.update(reading(78, after: 300), isLive: true, isEnabled: true, now: carTime.addingTimeInterval(300))
        XCTAssertEqual(
            share.update(nil, isLive: false, isEnabled: true, now: carTime.addingTimeInterval(330)),
            reading(78, after: 300)
        )
        XCTAssertNil(share.update(nil, isLive: false, isEnabled: true, now: carTime.addingTimeInterval(331)))
    }

    func testAlreadySentReadingIsNotSentAgain() {
        var share = HouseChargeShare(isConfigured: true)
        _ = share.update(reading(), isLive: true, isEnabled: true, now: carTime)
        XCTAssertNil(share.update(reading(), isLive: false, isEnabled: true, now: carTime.addingTimeInterval(120)))
        XCTAssertNil(share.update(reading(), isLive: true, isEnabled: true, now: carTime.addingTimeInterval(1_000)))
    }

    func testAFlappingLinkDoesNotPostEveryDrop() {
        var share = HouseChargeShare(isConfigured: true)
        _ = share.update(reading(), isLive: true, isEnabled: true, now: carTime)
        XCTAssertNil(share.update(reading(after: 20), isLive: false, isEnabled: true, now: carTime.addingTimeInterval(20)))
    }

    func testChangingToAnotherCarForgetsTheBolt() {
        var share = HouseChargeShare(isConfigured: true)
        _ = share.update(reading(), isLive: true, isEnabled: true, now: carTime)
        _ = share.update(reading(after: 200), isLive: true, isEnabled: true, now: carTime.addingTimeInterval(200))
        share.forgetCar()
        XCTAssertNil(share.update(nil, isLive: false, isEnabled: true, now: carTime.addingTimeInterval(210)))
    }

    // MARK: Sending

    private final class Calls: @unchecked Sendable { var count = 0 }

    private func send(
        allowed: @escaping @Sendable () async -> Bool = { true },
        _ reply: @escaping @Sendable (Int) throws -> (Data, Int)
    ) async -> (HouseChargeOutcome, Int) {
        let calls = Calls()
        let outcome = await HouseChargeSender.send(reading(), key: key!, isAllowed: allowed) { _ in
            calls.count += 1
            return try reply(calls.count)
        }
        return (outcome, calls.count)
    }

    func testAcceptedFalseIsSuccess() async {
        let kept = await send { _ in (Data(#"{"ok":true,"accepted":true}"#.utf8), 200) }
        let older = await send { _ in (Data(#"{"ok":true,"accepted":false}"#.utf8), 200) }
        XCTAssertEqual(kept.0, .accepted)
        XCTAssertEqual(older.0, .newerReadingExists)
        XCTAssertEqual(older.1, 1)
    }

    func testNetworkErrorIsRetriedOnce() async {
        let recovered = await send { call in
            if call == 1 { throw URLError(.timedOut) }
            return (Data(#"{"ok":true,"accepted":true}"#.utf8), 200)
        }
        let dead = await send { _ in throw URLError(.notConnectedToInternet) }
        XCTAssertEqual(recovered.0, .accepted)
        XCTAssertEqual(recovered.1, 2)
        XCTAssertEqual(dead.0, .failed)
        XCTAssertEqual(dead.1, 2)
    }

    func testServerRefusalIsNotRetried() async {
        let refused = await send { _ in (Data(), 401) }
        XCTAssertEqual(refused.0, .failed)
        XCTAssertEqual(refused.1, 1)
    }

    func testTurningTheSettingOffStopsTheRetry() async {
        let gate = Calls()
        let result = await send(allowed: { gate.count += 1; return gate.count == 1 }) { _ in throw URLError(.timedOut) }
        XCTAssertEqual(result.0, .failed)
        XCTAssertEqual(result.1, 1)
    }
}
