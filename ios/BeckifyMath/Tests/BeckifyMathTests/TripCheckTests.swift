@testable import BeckifyMath
import XCTest

final class TripCheckTests: XCTestCase {
    private let bolt = RouteEfficiency.Economy(shape: .electric, wattHoursPerMile: 251)
    private let truck = RouteEfficiency.Economy(shape: .engine, milesPerGallon: 20)

    private func check(
        _ economy: RouteEfficiency.Economy, percent: Double?, full: Double?, miles: Double, mph: Double = 60
    ) -> TripCheck.Result? {
        TripCheck.check(percent: percent, fullAmount: full, economy: economy, distanceMeters: miles * 1_609.344,
                        travelTime: miles / mph * 3_600)
    }

    func testAShortTripOnAFullBatteryIsComfortable() throws {
        let result = try XCTUnwrap(check(bolt, percent: 90, full: 65, miles: 50))
        XCTAssertEqual(result.answer, .yes)
        // The curve gives 1.141 at 60 mph: 50 mi × 251 Wh × 1.141 is 14.3 kWh, 22% of the pack.
        XCTAssertEqual(result.arrivalPercent, 68, accuracy: 0.5)
        XCTAssertNil(result.slowerByKph)
    }

    func testAThinMarginIsTightAndAnImpossibleOneIsNo() {
        XCTAssertEqual(check(bolt, percent: 30, full: 65, miles: 60)?.answer, .tight)
        XCTAssertEqual(check(bolt, percent: 20, full: 65, miles: 100)?.answer, .no)
    }

    func testColdWeatherCanChangeTheAnswer() throws {
        let mild = try XCTUnwrap(check(bolt, percent: 45, full: 65, miles: 65))
        let cold = try XCTUnwrap(check(bolt.adjusted(rangeChange: -0.3), percent: 45, full: 65, miles: 65))
        XCTAssertEqual(mild.answer, .yes)
        XCTAssertNotEqual(cold.answer, .yes)
        XCTAssertLessThan(cold.arrivalPercent, mild.arrivalPercent)
    }

    func testAGasCarIsAnsweredInGallons() throws {
        let result = try XCTUnwrap(check(truck, percent: 50, full: 26, miles: 100))
        XCTAssertEqual(result.answer, .yes)
        XCTAssertEqual(result.arrivalAmount, 13 - result.neededAmount, accuracy: 0.001)
        XCTAssertEqual(result.neededAmount, 4.5, accuracy: 0.5)
    }

    func testSlowingDownIsOfferedOnlyWhenItIsEnough() throws {
        let tight = try XCTUnwrap(check(bolt, percent: 45, full: 65, miles: 70, mph: 70))
        XCTAssertEqual(tight.answer, .tight)
        let slower = try XCTUnwrap(tight.slowerByKph)
        XCTAssertGreaterThan(slower, 0)
        let mph = 70 - slower / DriveUnitPreference.kmPerMile
        XCTAssertEqual(check(bolt, percent: 45, full: 65, miles: 70, mph: mph)?.answer, .yes)

        // 72 mi needs 19.785 kWh even 20% slower, just over the 19.78 that leaves the reserve.
        XCTAssertNil(check(bolt, percent: 45, full: 65, miles: 72, mph: 70)?.slowerByKph)
        XCTAssertNil(check(bolt, percent: 10, full: 65, miles: 200, mph: 70)?.slowerByKph)
        XCTAssertNil(check(bolt, percent: 30, full: 65, miles: 65, mph: 25)?.slowerByKph, "slowing in town saves little")
    }

    func testNoAnswerIsGivenWithoutRealFigures() {
        XCTAssertNil(check(bolt, percent: nil, full: 65, miles: 50))
        XCTAssertNil(check(bolt, percent: 50, full: nil, miles: 50))
        XCTAssertNil(check(bolt, percent: 120, full: 65, miles: 50))
        XCTAssertNil(check(bolt, percent: 50, full: 0, miles: 50))
        XCTAssertNil(check(bolt, percent: 50, full: 65, miles: 0))
        XCTAssertNil(check(.init(shape: .electric), percent: 50, full: 65, miles: 50))
        XCTAssertNil(check(bolt, percent: .nan, full: 65, miles: 50))
    }

    // MARK: What the driver reads

    private let us = DriveUnitPreference.systemDefault(measurementSystem: "us")
    private let metric = DriveUnitPreference.systemDefault(measurementSystem: "metric")

    func testTheAnswerIsShortAndPlain() {
        XCTAssertEqual(check(bolt, percent: 90, full: 65, miles: 50)?.text(units: us), "You'll make it · 68% left")
        XCTAssertEqual(check(bolt, percent: 45, full: 65, miles: 70, mph: 70)?.text(units: us), "Tight · 11% left")
        XCTAssertEqual(check(bolt, percent: 20, full: 65, miles: 100)?.text(units: us), "Won't make it on this charge")
        XCTAssertEqual(check(truck, percent: 5, full: 26, miles: 100)?.text(units: us), "Won't make it on this tank")
    }

    func testAGasCarReadsInItsOwnUnits() throws {
        let trip = try XCTUnwrap(check(truck, percent: 50, full: 26, miles: 100))
        XCTAssertEqual(trip.text(units: us), String(format: "You'll make it · %.1f gal left", trip.arrivalAmount))
        XCTAssertEqual(trip.text(units: metric), String(format: "You'll make it · %.0f L left", trip.arrivalAmount * 3.785411784))
    }

    func testTheSlowerSpeedIsRoundedUpSoItIsEnough() throws {
        let tight = try XCTUnwrap(check(bolt, percent: 45, full: 65, miles: 70, mph: 70))
        let mph = Int((try XCTUnwrap(tight.slowerByKph) / DriveUnitPreference.kmPerMile).rounded(.up))
        XCTAssertEqual(tight.advice(units: us), "About \(mph) mph slower would leave a safe margin")
        XCTAssertNil(check(bolt, percent: 90, full: 65, miles: 50)?.advice(units: us))
    }

    func testColdOnlyChangesAFigureTheCarHas() {
        XCTAssertEqual(bolt.adjusted(rangeChange: -0.2).wattHoursPerMile ?? 0, 313.75, accuracy: 0.001)
        XCTAssertEqual(bolt.adjusted(rangeChange: nil), bolt)
        XCTAssertEqual(bolt.adjusted(rangeChange: -1), bolt)
        XCTAssertEqual(truck.adjusted(rangeChange: -0.2), truck, "the temperature curve is for electric cars")
    }
}
