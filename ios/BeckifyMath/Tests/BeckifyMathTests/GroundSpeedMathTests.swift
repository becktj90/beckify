import XCTest
@testable import BeckifyMath

final class GroundSpeedMathTests: XCTestCase {
    private typealias M = GroundSpeedMath

    // MARK: Conversions

    func testExactFactors() {
        XCTAssertEqual(GroundSpeedUnit.milesPerHour.metersPerSecond, 0.44704, accuracy: 1e-12)
        XCTAssertEqual(GroundSpeedUnit.kilometersPerHour.metersPerSecond, 1 / 3.6, accuracy: 1e-12)
        XCTAssertEqual(GroundSpeedUnit.knots.metersPerSecond, 1852.0 / 3600.0, accuracy: 1e-12)
        XCTAssertEqual(GroundSpeedUnit.feetPerSecond.metersPerSecond, 0.3048, accuracy: 1e-12)
    }

    func testConversions() throws {
        XCTAssertEqual(try XCTUnwrap(M.convert(60, from: .milesPerHour, to: .kilometersPerHour)), 96.56064, accuracy: 1e-4)
        XCTAssertEqual(try XCTUnwrap(M.convert(100, from: .kilometersPerHour, to: .milesPerHour)), 62.1371, accuracy: 1e-3)
        XCTAssertEqual(try XCTUnwrap(M.convert(10, from: .metersPerSecond, to: .milesPerHour)), 22.3694, accuracy: 1e-3)
        XCTAssertEqual(try XCTUnwrap(M.convert(60, from: .milesPerHour, to: .knots)), 52.1386, accuracy: 1e-3)
        XCTAssertEqual(try XCTUnwrap(M.convert(60, from: .milesPerHour, to: .feetPerSecond)), 88, accuracy: 1e-9)
        for unit in GroundSpeedUnit.allCases {
            let back = try XCTUnwrap(M.convert(try XCTUnwrap(M.convert(42, from: .milesPerHour, to: unit)), from: unit, to: .milesPerHour))
            XCTAssertEqual(back, 42, accuracy: 1e-9, unit.label)
        }
        XCTAssertNil(M.convert(.nan, from: .milesPerHour, to: .knots))
        XCTAssertNil(M.convert(.infinity, from: .milesPerHour, to: .knots))
    }

    func testSystemUnits() {
        XCTAssertEqual(GroundUnitSystem.us.speedLabel, "mph")
        XCTAssertEqual(GroundUnitSystem.metric.speedLabel, "km/h")
        XCTAssertEqual(GroundUnitSystem.us.per100Label, "100 mi")
        XCTAssertEqual(GroundUnitSystem.metric.per100Label, "100 km")
        XCTAssertEqual(GroundUnitSystem.us.metersPerSecond(fromSpeed: 1), 0.44704, accuracy: 1e-12)
        XCTAssertEqual(GroundUnitSystem.metric.speed(fromMetersPerSecond: 1), 3.6, accuracy: 1e-12)
    }

    // MARK: Minutes per 100 and marginal savings

    func testMinutesPer100CheckValues() throws {
        XCTAssertEqual(try XCTUnwrap(M.minutesPer100(speed: 30)), 200, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(M.minutesPer100(speed: 60)), 100, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(M.minutesPer100(speed: 70)), 85.714, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(M.minutesPer100(speed: 80)), 75, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(M.minutesPer100(speed: 90)), 66.667, accuracy: 0.01)
    }

    func testMarginalSavingsCheckValues() throws {
        XCTAssertEqual(try XCTUnwrap(M.marginalMinutesSaved(speed: 30)), 50, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(M.marginalMinutesSaved(speed: 60)), 14.286, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(M.marginalMinutesSaved(speed: 70)), 10.714, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(M.marginalMinutesSaved(speed: 80)), 8.333, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(M.marginalMinutesSaved(speed: 90)), 6.667, accuracy: 0.01)
    }

    func testMarginalSavingsShrinkAsSpeedRises() throws {
        var previous = Double.infinity
        for v in stride(from: 20.0, through: 150.0, by: 5.0) {
            let saved = try XCTUnwrap(M.marginalMinutesSaved(speed: v))
            XCTAssertLessThan(saved, previous, "v=\(v)")
            previous = saved
        }
    }

    func testPercentTimeSaved() throws {
        // 60 -> 70: saves 14.286 of 100 min.
        XCTAssertEqual(try XCTUnwrap(M.percentTimeSaved(speed: 60)), 14.2857, accuracy: 0.001)
        // Identity: percent = 10 / (v + 10).
        XCTAssertEqual(try XCTUnwrap(M.fractionTimeSaved(speed: 90)), 10.0 / 100.0, accuracy: 1e-12)
        XCTAssertEqual(try XCTUnwrap(M.fractionTimeSaved(speed: 30, step: 30)), 0.5, accuracy: 1e-12)
    }

    func testBadInputsReturnNil() {
        for bad in [0.0, -1, -60, .nan, .infinity, -.infinity] {
            XCTAssertNil(M.minutesPer100(speed: bad), "\(bad)")
            XCTAssertNil(M.marginalMinutesSaved(speed: bad), "\(bad)")
            XCTAssertNil(M.percentTimeSaved(speed: bad), "\(bad)")
            XCTAssertNil(M.tripMinutes(distance: 100, speed: bad), "\(bad)")
            XCTAssertNil(M.tripMinutesSaved(distance: 100, speed: bad, reference: 65), "\(bad)")
            XCTAssertNil(M.tripMinutesSaved(distance: 100, speed: 65, reference: bad), "\(bad)")
        }
        XCTAssertNil(M.marginalMinutesSaved(speed: 60, step: 0))
        XCTAssertNil(M.marginalMinutesSaved(speed: 60, step: -5))
        XCTAssertNil(M.tripMinutes(distance: -1, speed: 60))
        XCTAssertNil(M.tripMinutes(distance: .nan, speed: 60))
        XCTAssertNil(M.tripMinutesSaved(distance: -1, speed: 60, reference: 60))
    }

    // MARK: Trips

    func testTripMinutes() throws {
        XCTAssertEqual(try XCTUnwrap(M.tripMinutes(distance: 100, speed: 60)), 100, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(M.tripMinutes(distance: 50, speed: 75)), 40, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(M.tripMinutes(distance: 0, speed: 75)), 0, accuracy: 1e-12)
    }

    func testTripSavingsSign() throws {
        // Faster than the reference saves time.
        let saves = try XCTUnwrap(M.tripMinutesSaved(distance: 100, speed: 75, reference: 65))
        let expected: Double = 6000.0 * (1.0 / 65.0 - 1.0 / 75.0)
        XCTAssertEqual(saves, expected, accuracy: 1e-9)
        XCTAssertGreaterThan(saves, 0)
        XCTAssertEqual(saves, 12.3077, accuracy: 1e-3)
        // Slower than the reference loses time (negative).
        let loses = try XCTUnwrap(M.tripMinutesSaved(distance: 100, speed: 55, reference: 65))
        XCTAssertLessThan(loses, 0)
        XCTAssertEqual(loses, -(try XCTUnwrap(M.tripMinutesSaved(distance: 100, speed: 65, reference: 55))), accuracy: 1e-9)
        // Same speed is exactly zero.
        XCTAssertEqual(try XCTUnwrap(M.tripMinutesSaved(distance: 250, speed: 65, reference: 65)), 0, accuracy: 1e-12)
        // Savings equal the difference of the two trip times.
        let a = try XCTUnwrap(M.tripMinutes(distance: 250, speed: 55))
        let b = try XCTUnwrap(M.tripMinutes(distance: 250, speed: 80))
        XCTAssertEqual(try XCTUnwrap(M.tripMinutesSaved(distance: 250, speed: 80, reference: 55)), a - b, accuracy: 1e-9)
    }

    func testPresets() {
        XCTAssertEqual(GroundUnitSystem.us.referencePresets, [55, 60, 65, 70])
        XCTAssertEqual(GroundUnitSystem.metric.referencePresets, [90, 100, 110])
        XCTAssertEqual(GroundUnitSystem.us.tripDistancePresets, [10, 25, 50, 100, 250])
        XCTAssertEqual(GroundUnitSystem.metric.tripDistancePresets, [10, 25, 50, 100, 250, 400])
        XCTAssertEqual(GroundUnitSystem.us.comparisonSpeeds, [55, 65, 75, 85])
        XCTAssertEqual(GroundUnitSystem.metric.comparisonSpeeds, [90, 100, 110, 130])
        XCTAssertEqual(GroundUnitSystem.us.sliderRange, 5...120)
        XCTAssertEqual(GroundUnitSystem.metric.sliderRange, 10...200)
        for system in GroundUnitSystem.allCases {
            XCTAssertTrue(system.sliderRange.contains(system.defaultManualSpeed))
            XCTAssertTrue(system.referencePresets.contains(system.defaultReference))
            XCTAssertTrue(system.tripDistancePresets.contains(system.defaultTripDistance))
        }
    }

    // MARK: Curve

    func testCurveIsMonotonicDecreasing() throws {
        for system in GroundUnitSystem.allCases {
            let points = M.curve(system: system, count: 40)
            XCTAssertEqual(points.count, 40)
            XCTAssertEqual(points.first?.speed, system.curveRange.lowerBound)
            XCTAssertEqual(try XCTUnwrap(points.last).speed, system.curveRange.upperBound, accuracy: 1e-9)
            for (a, b) in zip(points, points.dropFirst()) {
                XCTAssertGreaterThan(b.speed, a.speed)
                XCTAssertLessThan(b.minutesPer100, a.minutesPer100)
                XCTAssertEqual(a.minutesPer100, 6000 / a.speed, accuracy: 1e-9)
            }
        }
    }

    func testCurveGuardsBadRanges() {
        XCTAssertTrue(M.curve(range: 0...10).isEmpty)
        XCTAssertTrue(M.curve(range: 50...50).isEmpty)
        XCTAssertTrue(M.curve(range: 10...(.infinity)).isEmpty)
        XCTAssertEqual(M.curve(range: 10...20, count: 0).count, 2)
    }

    func testMarkerPosition() throws {
        let range = GroundUnitSystem.us.curveRange
        let lo = try XCTUnwrap(M.markerPosition(speed: 10, range: range))
        XCTAssertEqual(lo.x, 0, accuracy: 1e-12)
        XCTAssertEqual(lo.y, 1, accuracy: 1e-12)
        XCTAssertFalse(lo.isClamped)
        let hi = try XCTUnwrap(M.markerPosition(speed: 120, range: range))
        XCTAssertEqual(hi.x, 1, accuracy: 1e-12)
        XCTAssertEqual(hi.y, 0, accuracy: 1e-12)
        let mid = try XCTUnwrap(M.markerPosition(speed: 65, range: range))
        XCTAssertTrue((0...1).contains(mid.x) && (0...1).contains(mid.y))
        let over = try XCTUnwrap(M.markerPosition(speed: 200, range: range))
        XCTAssertTrue(over.isClamped)
        XCTAssertEqual(over.x, 1, accuracy: 1e-12)
        XCTAssertTrue(try XCTUnwrap(M.markerPosition(speed: 2, range: range)).isClamped)
        XCTAssertNil(M.markerPosition(speed: 0, range: range))
        XCTAssertNil(M.markerPosition(speed: -5, range: range))
        XCTAssertNil(M.markerPosition(speed: .nan, range: range))
    }

    // MARK: Comparison table

    func testComparisonRows() throws {
        let rows = M.comparisonRows(system: .us, tripDistance: 100, reference: 65)
        XCTAssertEqual(rows.map(\.speed), [55, 65, 75, 85])
        XCTAssertEqual(rows[0].minutesPer100, 6000 / 55.0, accuracy: 1e-9)
        XCTAssertEqual(rows[1].savedVsReference, 0, accuracy: 1e-9)
        XCTAssertLessThan(rows[0].savedVsReference, 0)
        XCTAssertGreaterThan(rows[2].savedVsReference, 0)
        XCTAssertGreaterThan(rows[3].savedVsReference, rows[2].savedVsReference)
        XCTAssertEqual(rows[2].tripMinutes, 80, accuracy: 1e-9)
        // Diminishing returns: each +10 chip saves less than the previous one per mph.
        let gain1 = rows[2].savedVsReference - rows[1].savedVsReference
        let gain2 = rows[3].savedVsReference - rows[2].savedVsReference
        XCTAssertLessThan(gain2, gain1)
        XCTAssertEqual(M.comparisonRows(system: .metric, tripDistance: 100, reference: 100).map(\.speed), [90, 100, 110, 130])
        XCTAssertTrue(M.comparisonRows(system: .us, tripDistance: 100, reference: 0).isEmpty)
        XCTAssertTrue(M.comparisonRows(system: .us, tripDistance: -1, reference: 65).isEmpty)
    }

    // MARK: Gauge fills

    func testGaugeFillsStayInUnitRange() {
        for system in GroundUnitSystem.allCases {
            for v in [-5.0, 0, 1, 30, 65, 120, 500, .nan] {
                for fill in [
                    M.speedGaugeFill(speed: v, system: system),
                    M.minutesGaugeFill(speed: v, system: system),
                    M.marginalGaugeFill(speed: v, system: system),
                ] {
                    XCTAssertTrue((0...1).contains(fill), "\(system) v=\(v) fill=\(fill)")
                }
            }
            XCTAssertEqual(M.minutesGaugeFill(speed: system.gaugeLowSpeed, system: system), 0, accuracy: 1e-12)
            XCTAssertEqual(M.minutesGaugeFill(speed: system.gaugeMaxSpeed, system: system), 1, accuracy: 1e-12)
            XCTAssertEqual(M.marginalGaugeFill(speed: system.gaugeLowSpeed, system: system), 1, accuracy: 1e-12)
            XCTAssertLessThan(
                M.marginalGaugeFill(speed: system.gaugeLowSpeed * 2, system: system),
                M.marginalGaugeFill(speed: system.gaugeLowSpeed, system: system)
            )
        }
    }

    // MARK: GPS classification

    func testGPSSpeedClassification() {
        XCTAssertEqual(M.classifyGPSSpeed(-1), .invalid)
        XCTAssertEqual(M.classifyGPSSpeed(-0.0001), .invalid)
        XCTAssertEqual(M.classifyGPSSpeed(.nan), .invalid)
        XCTAssertEqual(M.classifyGPSSpeed(.infinity), .invalid)
        XCTAssertEqual(M.classifyGPSSpeed(-.infinity), .invalid)
        XCTAssertEqual(M.classifyGPSSpeed(0), .stationary)
        XCTAssertEqual(M.classifyGPSSpeed(0.49), .stationary)
        XCTAssertEqual(M.classifyGPSSpeed(0.5), .moving)
        XCTAssertEqual(M.classifyGPSSpeed(29), .moving)
    }

    func testFixQuality() {
        XCTAssertEqual(M.fixQuality(horizontalAccuracy: -1), .none)
        XCTAssertEqual(M.fixQuality(horizontalAccuracy: .nan), .none)
        XCTAssertEqual(M.fixQuality(horizontalAccuracy: 0), .good)
        XCTAssertEqual(M.fixQuality(horizontalAccuracy: 10), .good)
        XCTAssertEqual(M.fixQuality(horizontalAccuracy: 10.1), .fair)
        XCTAssertEqual(M.fixQuality(horizontalAccuracy: 30), .fair)
        XCTAssertEqual(M.fixQuality(horizontalAccuracy: 30.1), .poor)
        XCTAssertEqual(M.fixQuality(horizontalAccuracy: 500), .poor)
        XCTAssertEqual(GroundFixQuality.none.label, "No fix")
    }

    func testSpeedAccuracyValidity() {
        XCTAssertNil(M.validSpeedAccuracy(-1))
        XCTAssertNil(M.validSpeedAccuracy(.nan))
        XCTAssertEqual(M.validSpeedAccuracy(0.4), 0.4)
        XCTAssertEqual(M.validSpeedAccuracy(0), 0)
    }

    func testEstimableFloor() {
        XCTAssertFalse(M.isEstimable(metersPerSecond: 0))
        XCTAssertFalse(M.isEstimable(metersPerSecond: 0.6))
        XCTAssertFalse(M.isEstimable(metersPerSecond: 1.3))
        XCTAssertTrue(M.isEstimable(metersPerSecond: 1.35))
        XCTAssertTrue(M.isEstimable(metersPerSecond: 30))
        XCTAssertFalse(M.isEstimable(metersPerSecond: .nan))
        XCTAssertFalse(M.isEstimable(metersPerSecond: -4))
        // The floor is 3 mph.
        XCTAssertEqual(GroundSpeedMath.minimumEstimableMetersPerSecond / 0.44704, 3, accuracy: 1e-9)
    }

    func testStaleness() {
        XCTAssertFalse(M.isStale(ageSeconds: 0))
        XCTAssertFalse(M.isStale(ageSeconds: 5))
        XCTAssertTrue(M.isStale(ageSeconds: 5.1))
        XCTAssertTrue(M.isStale(ageSeconds: -1))
        XCTAssertTrue(M.isStale(ageSeconds: .nan))
    }

    // MARK: Formatting

    func testFormatMinutes() {
        XCTAssertEqual(M.formatMinutes(0), "0.0 min")
        XCTAssertEqual(M.formatMinutes(12.34), "12.3 min")
        XCTAssertEqual(M.formatMinutes(59.94), "59.9 min")
        XCTAssertEqual(M.formatMinutes(59.96), "1 h 0.0 min")
        XCTAssertEqual(M.formatMinutes(85.714), "1 h 25.7 min")
        XCTAssertEqual(M.formatMinutes(200), "3 h 20.0 min")
        XCTAssertEqual(M.formatMinutes(-7.69), "−7.7 min")
        XCTAssertEqual(M.formatMinutes(-0.01), "0.0 min")
        XCTAssertNil(M.formatMinutes(.nan))
        XCTAssertNil(M.formatMinutes(.infinity))
    }

    func testSavingsPhrase() {
        XCTAssertEqual(M.savingsPhrase(7.69), "saves 7.7 min")
        XCTAssertEqual(M.savingsPhrase(-7.69), "loses 7.7 min")
        XCTAssertEqual(M.savingsPhrase(0), "same time")
        XCTAssertEqual(M.savingsPhrase(0.04), "same time")
        XCTAssertEqual(M.savingsPhrase(90), "saves 1 h 30.0 min")
        XCTAssertNil(M.savingsPhrase(.nan))
    }
}
