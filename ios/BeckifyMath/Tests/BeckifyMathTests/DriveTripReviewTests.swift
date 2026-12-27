import XCTest
@testable import BeckifyMath

final class DriveTripReviewTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    private func drive(_ speeds: [Double?], offset: Int = 0) -> DriveTripStats {
        var trip = DriveTripStats()
        for (second, speed) in speeds.enumerated() {
            trip.add(speedKph: speed, at: start.addingTimeInterval(Double(second + offset)))
        }
        return trip
    }

    func testOnlyInternalStopsCountAndParkingDoesNotChangeReview() throws {
        var trip = drive([0, 0, 0, 36, 36, 0, 0, 0, 0, 0, 36, 36, 0])
        let review = try XCTUnwrap(trip.review.summary())
        XCTAssertEqual(review.start, start.addingTimeInterval(2))
        XCTAssertEqual(review.elapsed, 10)
        XCTAssertEqual(review.kilometers, 0.04, accuracy: 1e-9)
        XCTAssertEqual(review.moving, 6)
        XCTAssertEqual(review.stopped, 4)
        XCTAssertEqual(review.stops, 1)
        XCTAssertEqual(review.longestStop, 4)
        XCTAssertEqual(review.missing, 0)
        XCTAssertEqual(review.peakKph, 36)
        for i in 13...50 { trip.add(speedKph: 0, at: start.addingTimeInterval(Double(i))) }
        XCTAssertEqual(trip.review.summary(), review)
        trip.reset()
        XCTAssertNil(trip.review.summary())
    }

    func testGapsCannotBecomeStopsOrPaceClaims() throws {
        var trip = drive([36, 36, 36, 0, 0, 0, nil, 0, 0, 0, 36, 36, 36])
        trip.add(speedKph: 36, at: start.addingTimeInterval(32))
        trip.add(speedKph: 36, at: start.addingTimeInterval(33))
        let review = try XCTUnwrap(trip.review.summary())
        XCTAssertEqual(review.stopped, 4)
        XCTAssertEqual(review.stops, 0)
        XCTAssertEqual(review.longestStop, 2)
        XCTAssertEqual(review.missing, 22)
        XCTAssertNil(review.compared(to: review))
    }

    func testShortNoiseAndInvalidSamplesCannotCreateTrips() {
        XCTAssertNil(drive([0, 0, 0, 0, 0, 0, 0]).review.summary())
        XCTAssertNil(drive([10, 20, .nan, -5, 301, .infinity, 10, 20]).review.summary())
        var trip = drive([40, 40, 40, 40, 40, 40])
        let before = trip
        trip.add(speedKph: 140, at: start)
        trip.add(speedKph: 180, at: start.addingTimeInterval(5))
        XCTAssertEqual(trip, before)
    }

    func testDistancePaceAndStopEffectsExplainTotal() throws {
        let earlier = try XCTUnwrap(drive(Array(repeating: 36, count: 11)).review.summary())
        let later = try XCTUnwrap(drive([72, 72, 72, 0, 0, 0, 0, 72, 72, 72, 72, 72]).review.summary())
        let change = try XCTUnwrap(later.compared(to: earlier))
        XCTAssertEqual(change.elapsed, 1)
        XCTAssertEqual(change.distanceEffect, 4, accuracy: 1e-8)
        XCTAssertEqual(change.paceEffect, -6, accuracy: 1e-8)
        XCTAssertEqual(change.stopped, 3)
        XCTAssertEqual(change.distanceEffect + change.paceEffect + change.stopped, change.elapsed, accuracy: 1e-8)
    }

    func testNamedComparisonsAndLocalStorage() throws {
        let first = try XCTUnwrap(drive(Array(repeating: 36, count: 11)).review.summary(name: "  Commute "))
        let second = try XCTUnwrap(drive(Array(repeating: 40, count: 11), offset: 90).review.summary(name: "commute"))
        var journal = DriveTripJournal()
        XCTAssertTrue(journal.save(first))
        XCTAssertFalse(journal.save(first))
        XCTAssertTrue(journal.save(second))
        let copy = DriveTripJournal(data: try journal.encoded())
        XCTAssertEqual(copy.entries, [second, first])
        XCTAssertEqual(copy.previous(for: second), first)
        XCTAssertNil(copy.previous(for: first))
        journal.remove(first.id)
        XCTAssertEqual(journal.entries, [second])
        XCTAssertTrue(DriveTripJournal(data: Data([0])).entries.isEmpty)
    }

    func testRepeatDriveMediansExcludeGapsAndOtherNames() throws {
        var journal = DriveTripJournal()
        let first = try XCTUnwrap(drive(Array(repeating: 50, count: 11)).review.summary(name: "Work"))
        journal.save(first)
        journal.save(try XCTUnwrap(drive(Array(repeating: 50, count: 31), offset: 100).review.summary(name: "work")))
        journal.save(try XCTUnwrap(drive(Array(repeating: 50, count: 65), offset: 200).review.summary(name: "Home")))
        journal.save(try XCTUnwrap(drive([50, 50, 50, nil, 50, 50, 50, 50], offset: 300).review.summary(name: "Work")))
        XCTAssertNil(journal.pattern(for: first))
        journal.save(try XCTUnwrap(drive(Array(repeating: 50, count: 21), offset: 400).review.summary(name: "Work")))
        XCTAssertEqual(journal.pattern(for: first)?.median, 20)
        journal.save(try XCTUnwrap(drive(Array(repeating: 50, count: 61), offset: 500).review.summary(name: "Work")))
        let pattern = try XCTUnwrap(journal.pattern(for: first))
        XCTAssertEqual(pattern.count, 4)
        XCTAssertEqual(pattern.median, 25)
        XCTAssertEqual(pattern.medianStopped, 0)
        XCTAssertEqual(pattern.shortest, 10)
        XCTAssertEqual(pattern.longest, 60)
    }

    func testFullJournalProtectsOldTrips() throws {
        var journal = DriveTripJournal()
        for index in 0...DriveTripJournal.limit {
            let trip = drive(Array(repeating: 60, count: 6), offset: index * 10)
            XCTAssertEqual(journal.save(try XCTUnwrap(trip.review.summary())), index < DriveTripJournal.limit)
        }
        XCTAssertEqual(journal.entries.last?.start, start)
    }

    func testASavedTripKeepsItsDriverScoreAndOldTripsStillOpen() throws {
        let old = #"[{"name":"Work","start":1000,"elapsed":600,"kilometers":8,"moving":500,"stopped":100,"stops":2,"longestStop":60,"peakKph":80}]"#
        var trip = try XCTUnwrap(DriveTripJournal(data: Data(old.utf8)).entries.first)
        XCTAssertNil(trip.driverScore)
        trip.driverScore = 96
        var journal = DriveTripJournal()
        journal.save(trip)
        XCTAssertEqual(DriveTripJournal(data: try journal.encoded()).entries.first?.driverScore, 96)
    }
}
