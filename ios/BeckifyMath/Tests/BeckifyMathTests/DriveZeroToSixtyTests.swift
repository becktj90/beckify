import XCTest
@testable import BeckifyMath

final class DriveZeroToSixtyTests: XCTestCase {
    private func at(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    private func feed(_ timer: inout ZeroToSixtyTimer, _ samples: [(Double, Double?)]) {
        for (t, kph) in samples {
            timer.add(speedKph: kph, at: at(t))
        }
    }

    /// A clean launch: standstill at t=0...1, then 20/45/70/95/105 kph.
    /// Start interpolates to t=1.1 (crossing 2 kph), the 60 mph crossing
    /// (96.56064 kph) interpolates to t≈5.156, so the run is ≈4.056 s.
    private func completedRun() -> ZeroToSixtyTimer {
        var timer = ZeroToSixtyTimer()
        feed(&timer, [(0, 0), (1, 0), (2, 20), (3, 45), (4, 70), (5, 95), (6, 105)])
        return timer
    }

    func testArmsOnlyAfterConfirmedStandstill() {
        var timer = ZeroToSixtyTimer()
        XCTAssertEqual(timer.phase, .waiting)
        timer.add(speedKph: 0, at: at(0))
        XCTAssertEqual(timer.phase, .waiting, "one standstill sample is not a confirmed stop")
        timer.add(speedKph: 0, at: at(1))
        XCTAssertEqual(timer.phase, .armed)
    }

    func testMovingWithoutStandstillNeverStarts() {
        var timer = ZeroToSixtyTimer()
        feed(&timer, [(0, 30), (1, 60), (2, 100)])
        XCTAssertEqual(timer.phase, .waiting)
        XCTAssertNil(timer.lastRunSeconds)
        XCTAssertEqual(timer.completedRuns, 0)
    }

    func testStartFinishRecordsInterpolatedTime() {
        let timer = completedRun()
        XCTAssertEqual(timer.phase, .finished)
        XCTAssertEqual(timer.completedRuns, 1)
        let expected = (5 + (ZeroToSixtyTimer.targetKph - 95) / 10) - 1.1
        XCTAssertEqual(timer.lastRunSeconds ?? -1, expected, accuracy: 0.001)
        XCTAssertEqual(timer.bestRunSeconds ?? -1, expected, accuracy: 0.001)
    }

    func testRearmKeepsResultAndPartialRunRecordsNothing() {
        var timer = completedRun()
        let first = timer.lastRunSeconds
        XCTAssertNotNil(first)
        // Coast down and stop: two standstill samples re-arm.
        feed(&timer, [(7, 60), (8, 0), (9, 0)])
        XCTAssertEqual(timer.phase, .armed)
        XCTAssertEqual(timer.lastRunSeconds, first, "re-arming must not erase the last run")
        // Partial run: up to 50 kph, then stop short of 60.
        feed(&timer, [(10, 30), (11, 50), (12, 0)])
        XCTAssertEqual(timer.phase, .armed, "stopping short leaves the timer armed for the next launch")
        XCTAssertEqual(timer.lastRunSeconds, first)
        XCTAssertEqual(timer.completedRuns, 1)
    }

    func testPartialRunOnFreshTimerRecordsNothing() {
        var timer = ZeroToSixtyTimer()
        feed(&timer, [(0, 0), (1, 0), (2, 25), (3, 50), (4, 0)])
        XCTAssertNil(timer.lastRunSeconds)
        XCTAssertEqual(timer.completedRuns, 0)
        XCTAssertEqual(timer.phase, .armed)
    }

    func testDropoutDiscardsRunAndRequiresFreshStandstill() {
        var timer = ZeroToSixtyTimer()
        feed(&timer, [(0, 0), (1, 0), (2, 30)])
        XCTAssertEqual(timer.phase, .running)
        timer.add(speedKph: nil, at: at(3))
        XCTAssertEqual(timer.phase, .waiting)
        XCTAssertNil(timer.lastRunSeconds)
        // Moving again without a standstill must not resume the run.
        timer.add(speedKph: 40, at: at(4))
        XCTAssertEqual(timer.phase, .waiting)
        feed(&timer, [(5, 0), (6, 0)])
        XCTAssertEqual(timer.phase, .armed)
    }

    func testLongGapDiscardsRun() {
        var timer = ZeroToSixtyTimer()
        feed(&timer, [(0, 0), (1, 0), (2, 30)])
        XCTAssertEqual(timer.phase, .running)
        timer.add(speedKph: 50, at: at(12))
        XCTAssertEqual(timer.phase, .waiting)
        XCTAssertNil(timer.lastRunSeconds)
        XCTAssertEqual(timer.completedRuns, 0)
    }

    func testSingleSampleSpikeToSixtyRecordsNothing() {
        var timer = ZeroToSixtyTimer()
        feed(&timer, [(0, 0), (1, 0), (2, 120)])
        XCTAssertNil(timer.lastRunSeconds)
        XCTAssertEqual(timer.completedRuns, 0)
        XCTAssertEqual(timer.phase, .waiting, "a spike must be followed by a fresh standstill")
    }

    func testBestKeepsFastestAcrossRuns() {
        var timer = completedRun()
        let first = timer.lastRunSeconds ?? -1
        // Second, slower run: start interpolates to t≈8.133, finish to t≈12.656.
        feed(&timer, [(7, 0), (8, 0), (9, 15), (10, 40), (11, 65), (12, 90), (13, 100)])
        XCTAssertEqual(timer.completedRuns, 2)
        XCTAssertGreaterThan(timer.lastRunSeconds ?? 0, first)
        XCTAssertEqual(timer.bestRunSeconds ?? -1, first, accuracy: 0.001)
    }

    func testResetClearsEverything() {
        var timer = completedRun()
        timer.reset()
        XCTAssertEqual(timer.phase, .waiting)
        XCTAssertNil(timer.lastRunSeconds)
        XCTAssertNil(timer.bestRunSeconds)
        XCTAssertEqual(timer.completedRuns, 0)
    }
}
