import XCTest
@testable import BeckifyMath

final class CarPlayPublishClockTests: XCTestCase {
    private enum Screen: Hashable { case home, detail }
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func testFirstPublishIsImmediate() {
        XCTAssertTrue(CarPlayPublishClock<Screen>().isDue(.home, now: start))
    }

    func testNeverSoonerThanTenSeconds() {
        var clock = CarPlayPublishClock<Screen>()
        clock.mark(.home, at: start)
        XCTAssertFalse(clock.isDue(.home, now: start.addingTimeInterval(9.99)))
        XCTAssertTrue(clock.isDue(.home, now: start.addingTimeInterval(10)))
    }

    func testNextCheckIsTheDueMomentItself() {
        var clock = CarPlayPublishClock<Screen>()
        clock.mark(.home, at: start)
        let next = clock.nextCheck(for: [.home], now: start.addingTimeInterval(0.4))
        XCTAssertEqual(next, start.addingTimeInterval(10))
        XCTAssertTrue(clock.isDue(.home, now: next))
    }

    func testUnchangedDataIsRecheckedAfterOneSecond() {
        var clock = CarPlayPublishClock<Screen>()
        clock.mark(.home, at: start)
        let now = start.addingTimeInterval(12)
        XCTAssertEqual(clock.nextCheck(for: [.home], now: now), now.addingTimeInterval(1))
    }

    func testOpeningAScreenLeavesTheOtherClockAlone() {
        var clock = CarPlayPublishClock<Screen>()
        clock.mark(.home, at: start)
        let tap = start.addingTimeInterval(7)
        clock.mark(.detail, at: tap)
        // Home is still due at 10 s; the screen just opened waits until 17 s.
        XCTAssertEqual(clock.nextCheck(for: [.home, .detail], now: tap), start.addingTimeInterval(10))
        XCTAssertFalse(clock.isDue(.detail, now: start.addingTimeInterval(16.9)))
        XCTAssertTrue(clock.isDue(.detail, now: start.addingTimeInterval(17)))
    }

    func testClockSetBackDoesNotFreezeTheScreen() {
        var clock = CarPlayPublishClock<Screen>()
        clock.mark(.home, at: start)
        XCTAssertTrue(clock.isDue(.home, now: start.addingTimeInterval(-3_600)))
    }
}
