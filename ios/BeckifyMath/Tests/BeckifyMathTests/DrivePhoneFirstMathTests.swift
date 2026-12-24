import XCTest
@testable import BeckifyMath

/// Rebuild (Dec 20, 2026): phone-first Drive math — diminishing return,
/// pace, best range speed, GPS smoothing, grade, trip accumulation, and
/// the availability-driven tile planner/builder. No car, no adapter, no
/// profile anywhere in this file: that is the point.
final class DrivePhoneFirstMathTests: XCTestCase {
    private let us = DriveUnitPreference.systemDefault(measurementSystem: "us")
    private let metric = DriveUnitPreference.systemDefault(measurementSystem: "metric")

    // MARK: Diminishing return and pace

    func testPaceAt50Is120MinutesPer100() {
        XCTAssertEqual(DiminishingReturnMath.paceMinutesPer100(speed: 50) ?? -1, 120, accuracy: 0.001)
        XCTAssertNil(DiminishingReturnMath.paceMinutesPer100(speed: 0))
    }

    func testMinutesSavedFallsWithSpeed() {
        // 50 -> 60 saves 20 minutes per 100; 100 -> 110 saves about 5.5.
        XCTAssertEqual(DiminishingReturnMath.minutesSavedPer100(speed: 50) ?? -1, 20, accuracy: 0.001)
        XCTAssertEqual(DiminishingReturnMath.minutesSavedPer100(speed: 100) ?? -1, 5.4545, accuracy: 0.01)
    }

    func testMinutesSavedBlankBelowMinimumSpeed() {
        XCTAssertNil(DiminishingReturnMath.minutesSavedPer100(speed: 3))
        XCTAssertNil(DiminishingReturnMath.gaugeFraction(speed: 3))
    }

    func testGaugeFractionAnchoredAt25() {
        // Full scale is the saving at 25 -> 35, so 25 reads full and
        // highway speeds read a small fraction.
        XCTAssertEqual(DiminishingReturnMath.gaugeFraction(speed: 25) ?? -1, 1, accuracy: 0.001)
        let highway = DiminishingReturnMath.gaugeFraction(speed: 70) ?? -1
        XCTAssertTrue(highway > 0 && highway < 0.25)
    }

    // MARK: Best range speed

    func testBestRangeSpeedFromDefaults() {
        // Recalibrated Dec 20, 2026: with a driven car's fixed load (2 kW)
        // and a compact-car aero term, the defaults optimum is a usable
        // road speed — (1000·2 / (2·0.009))^(1/3) ≈ 48 km/h — not the
        // 27.5 km/h the bare-awake 0.5 kW load produced.
        let estimate = BestRangeSpeed.estimate(planningWhPerKm: 180)
        XCTAssertNotNil(estimate)
        XCTAssertEqual(estimate?.speedKph ?? -1, 48.1, accuracy: 2.0)
        XCTAssertEqual(estimate?.usesDefaults, true)
    }

    func testBestRangeSpeedCalibratedByMeasurement() {
        // 180 Wh/km measured at 96.6 km/h calibrates the aero term, so the
        // answer is no longer the defaults answer and says so.
        let estimate = BestRangeSpeed.estimate(measuredWhPerKm: 180, measuredSpeedKph: 96.6)
        XCTAssertNotNil(estimate)
        XCTAssertEqual(estimate?.usesDefaults, false)
        XCTAssertEqual(estimate?.speedKph ?? -1, 44.7, accuracy: 2.0)
    }

    func testBestRangeSpeedCalibrationClampsImplausibleAero() {
        // The Bolt fixture that read 11 mph in the #552 CI screenshots:
        // 290 Wh/mi (180 Wh/km) as a trip average at 54 km/h implies a raw
        // aero coefficient of 0.030 — a drag area no production car has.
        // Clamped to the plausible band, the optimum is ≈ 41.5 km/h.
        let estimate = BestRangeSpeed.estimate(measuredWhPerKm: 290 / DriveUnitPreference.kmPerMile, measuredSpeedKph: 54)
        XCTAssertNotNil(estimate)
        XCTAssertEqual(estimate?.usesDefaults, false)
        XCTAssertEqual(estimate?.speedKph ?? -1, 41.5, accuracy: 2.0)
        XCTAssertEqual(
            BestRangeSpeed.calibratedAeroCoefficient(measuredWhPerKm: 290 / DriveUnitPreference.kmPerMile, measuredSpeedKph: 54) ?? -1,
            BestRangeSpeed.aeroCoefficientRange.upperBound,
            accuracy: 0.0001
        )
    }

    func testBestRangeSpeedNeedsSomeEfficiencyFigure() {
        XCTAssertNil(BestRangeSpeed.estimate())
        XCTAssertNil(BestRangeSpeed.calibratedAeroCoefficient(measuredWhPerKm: 180, measuredSpeedKph: 10))
    }

    func testBestRangeSpeedClampedToRoadBand() {
        // An absurd fixed load pushes the raw optimum past the band.
        let estimate = BestRangeSpeed.estimate(planningWhPerKm: 180, accessoryKW: 50)
        XCTAssertEqual(estimate?.speedKph ?? -1, BestRangeSpeed.speedBandKph.upperBound, accuracy: 0.001)
    }

    // MARK: GPS smoothing, grade, trip

    func testGPSSmootherRejectsImpossibleJump() {
        var smoother = GPSSpeedSmoother()
        XCTAssertEqual(smoother.add(speedMps: 10, at: 0) ?? -1, 10, accuracy: 0.001)
        // 10 -> 60 m/s in one second is 50 m/s^2: GPS noise, rejected.
        XCTAssertNil(smoother.add(speedMps: 60, at: 1))
        XCTAssertEqual(smoother.smoothedMps ?? -1, 10, accuracy: 0.001)
        // A real change over a longer window is accepted and smoothed.
        let next = smoother.add(speedMps: 14, at: 3)
        XCTAssertNotNil(next)
        XCTAssertTrue((next ?? 0) > 10 && (next ?? 99) < 14)
    }

    func testGPSSmootherAcceptsSustainedAcceleration() {
        // Codex P2 on #552: constant 4 m/s^2 (0, 4, 8, 12 m/s at 1 s
        // spacing) must not trip the outlier check. Against the lagging
        // smoothed value the 12 m/s sample looked like 8.3 m/s^2 and was
        // rejected; against the last raw accepted sample it is 4 m/s^2.
        var smoother = GPSSpeedSmoother()
        for (index, raw) in [0.0, 4.0, 8.0, 12.0].enumerated() {
            XCTAssertNotNil(smoother.add(speedMps: raw, at: TimeInterval(index)), "sample \(raw) m/s rejected")
        }
    }

    func testGradeMath() {
        XCTAssertEqual(GradeMath.gradePercent(riseMeters: 10, runMeters: 200) ?? -1, 5, accuracy: 0.001)
        XCTAssertNil(GradeMath.gradePercent(riseMeters: 10, runMeters: 5))
        XCTAssertEqual(GradeMath.gradeLabel(percent: 0.3), "Level")
        XCTAssertEqual(GradeMath.gradeLabel(percent: 5), "Uphill")
        XCTAssertEqual(GradeMath.gradeLabel(percent: -5), "Downhill")
    }

    func testGeoDistanceOneDegreeAtEquator() {
        let km = DriveGeoMath.distanceKm(lat1: 0, lon1: 0, lat2: 0, lon2: 1) ?? -1
        XCTAssertEqual(km, 111.19, accuracy: 0.5)
    }

    func testTripAccumulatorCountsMovingTrip() {
        var trip = GPSTripAccumulator()
        // Fixes 0.001 degrees of longitude apart at the equator (~111 m),
        // 10 s apart: about 40 km/h.
        for i in 0...5 {
            trip.add(latitude: 0, longitude: Double(i) * 0.001, speedKph: 40, at: TimeInterval(i * 10))
        }
        XCTAssertEqual(trip.distanceKm, 0.556, accuracy: 0.02)
        XCTAssertEqual(trip.averageMovingSpeedKph ?? -1, 40, accuracy: 3)
        XCTAssertEqual(trip.maxSpeedKph ?? -1, 40, accuracy: 0.001)
    }

    func testTripAccumulatorIgnoresParkedWander() {
        var trip = GPSTripAccumulator()
        trip.add(latitude: 28.0, longitude: -80.6, speedKph: 0, at: 0)
        trip.add(latitude: 28.00001, longitude: -80.60001, speedKph: 0, at: 10)
        XCTAssertEqual(trip.distanceKm, 0, accuracy: 0.0001)
        XCTAssertNil(trip.averageMovingSpeedKph)
    }

    func testTripAccumulatorCountsSlowMovement() {
        // Codex P2 on #552: 1 Hz fixes 4 m apart at 14.4 km/h. Each leg is
        // under the 5 m noise floor, but with the anchor held the
        // displacement accumulates: 60 s of it is a 240 m trip, not zero.
        var trip = GPSTripAccumulator()
        let metersPerDegreeLon = 111_320.0
        for second in 0...60 {
            trip.add(
                latitude: 0,
                longitude: Double(second) * 4.0 / metersPerDegreeLon,
                speedKph: nil,
                at: TimeInterval(second)
            )
        }
        XCTAssertEqual(trip.distanceKm, 0.240, accuracy: 0.01)
        XCTAssertEqual(trip.averageMovingSpeedKph ?? -1, 14.4, accuracy: 1.0)
        XCTAssertEqual(trip.maxSpeedKph ?? -1, 14.4, accuracy: 1.0)
    }

    // MARK: Tile planner

    func testPlannerPhoneOnlyOrder() {
        let signals = DriveSignalSet(
            gpsSpeedKph: 96.6, headingDegrees: 128, altitudeMeters: 312,
            gradePercent: 2.4, combinedG: 0.18, tripKm: 23.4, averageMovingSpeedKph: 54
        )
        XCTAssertEqual(
            DriveTilePlanner.orderedKinds(for: signals),
            [.speed, .diminishingReturn, .pace, .gForce, .trip, .heading, .grade, .altitude]
        )
    }

    func testPlannerEmptySignalsNoTiles() {
        XCTAssertEqual(DriveTilePlanner.orderedKinds(for: DriveSignalSet()), [])
    }

    func testPlannerAppendsOBDLayerAfterPhoneCore() {
        let signals = DriveSignalSet(
            gpsSpeedKph: 96.6, whPerMile: 290,
            socPercent: 89, powerKW: 40.3, rangeMiles: 214
        )
        let kinds = DriveTilePlanner.orderedKinds(for: signals)
        XCTAssertEqual(kinds.first, .speed)
        XCTAssertTrue(kinds.contains(.bestRangeSpeed))
        XCTAssertTrue(kinds.contains(.charge))
        XCTAssertLessThan(kinds.firstIndex(of: .speed) ?? 99, kinds.firstIndex(of: .charge) ?? -1)
        XCTAssertFalse(kinds.contains(.rpm))
    }

    // MARK: Phone-first tile builder

    private func phoneOnlyInput() -> DriveCarPlayTileInputs {
        DriveCarPlayTileInputs(
            layout: .evStandard,
            speedKph: 96.6, speedSource: "GPS",
            tripKm: 23.4, maxSpeedKph: 112, avgSpeedKph: 54,
            gradePercent: 2.4, altitudeMeters: 312, headingDegrees: 128, gForce: 0.18
        )
    }

    func testPhoneFirstBuilderNeedsNoAdapter() {
        let tiles = DriveCarPlayTiles.makePhoneFirst(phoneOnlyInput(), units: us)
        XCTAssertEqual(tiles.first?.kind, .speed)
        XCTAssertEqual(tiles.first?.value, "60")
        XCTAssertEqual(tiles.first?.note, "GPS")
        // Every tile present has a real value: no placeholder dashes.
        XCTAssertTrue(tiles.allSatisfy { $0.value != DriveCarPlayTiles.missing })
        XCTAssertFalse(tiles.contains { $0.kind == .charge })
        XCTAssertFalse(tiles.contains { $0.kind == .rpm })
    }

    func testPhoneFirstDiminishingReturnAndPaceValues() {
        let tiles = DriveCarPlayTiles.makePhoneFirst(phoneOnlyInput(), units: us)
        let dr = tiles.first { $0.kind == .diminishingReturn }
        // At 60 mph: 100 * 60 * (1/60 - 1/70) = 14.3 minutes per 100 mi.
        XCTAssertEqual(dr?.value, "14")
        let pace = tiles.first { $0.kind == .pace }
        XCTAssertEqual(pace?.value, "100")
    }

    func testPhoneFirstHeadingGradeAltitude() {
        let tiles = DriveCarPlayTiles.makePhoneFirst(phoneOnlyInput(), units: us)
        XCTAssertEqual(tiles.first { $0.kind == .heading }?.value, "SE")
        XCTAssertEqual(tiles.first { $0.kind == .grade }?.note, "Uphill")
        XCTAssertEqual(tiles.first { $0.kind == .altitude }?.value, "1024")
        XCTAssertEqual(tiles.first { $0.kind == .altitude }?.unit, "ft")
    }

    func testPhoneFirstBestRangeSpeedTileIsEstimate() {
        var input = phoneOnlyInput()
        input.whPerMile = 290
        input.efficiencyUsesDefaults = true
        let tiles = DriveCarPlayTiles.makePhoneFirst(input, units: us)
        let tile = tiles.first { $0.kind == .bestRangeSpeed }
        XCTAssertNotNil(tile)
        XCTAssertEqual(tile?.isEstimate, true)
        // Recalibrated defaults optimum is about 48 km/h, about 30 mph.
        XCTAssertEqual(tile?.value, "30")
    }

    func testBestRangeSpeedTileCalibratesFromMeasuredEfficiencyDespiteDefaultPack() {
        // Codex P2 on #552: the pack size still coming from the profile
        // defaults (planningUsesDefaults) must not discard a measured
        // Wh/mi. 290 Wh/mi measured at a 54 km/h trip average calibrates
        // (aero clamped to the plausible band) to about 41.5 km/h, 26 mph —
        // not the defaults answer and not the old 11 mph.
        var input = phoneOnlyInput()
        input.whPerMile = 290
        input.planningUsesDefaults = true
        input.efficiencyUsesDefaults = false
        let tiles = DriveCarPlayTiles.makePhoneFirst(input, units: us)
        let tile = tiles.first { $0.kind == .bestRangeSpeed }
        XCTAssertNotNil(tile)
        XCTAssertEqual(tile?.value, "26")
    }

    func testPhoneFirstAltitudeUsesAltitudePreferenceNotTemperature() {
        // Codex P2 on #552: UK units pair mph with Celsius. Altitude
        // follows the speed unit (feet with mph), so 312 m reads 1024 ft —
        // the temperature-derived code read 312 m.
        let uk = DriveUnitPreference.systemDefault(measurementSystem: "uk")
        let tiles = DriveCarPlayTiles.makePhoneFirst(phoneOnlyInput(), units: uk)
        XCTAssertEqual(tiles.first { $0.kind == .altitude }?.value, "1024")
        XCTAssertEqual(tiles.first { $0.kind == .altitude }?.unit, "ft")
    }

    func testPhoneFirstReadingsLeadWithPhoneSection() {
        let sections = DriveCarPlayReadings.makePhoneFirst(phoneOnlyInput(), units: us, link: "Live")
        XCTAssertEqual(sections.first?.header, "Phone")
        XCTAssertTrue(sections.first?.rows.contains { $0.title == "Diminishing return" } ?? false)
    }

    func testPhoneFirstReadingsDropDashRowsWhenNoAdapter() {
        // Phone-only input: no OBD signal at all. The layout sections must
        // not come back as pages of dashes; rows with real values (the
        // link state here) survive.
        let sections = DriveCarPlayReadings.makePhoneFirst(phoneOnlyInput(), units: us, link: "Live")
        let layoutRows = sections.dropFirst().flatMap(\.rows)
        XCTAssertTrue(layoutRows.allSatisfy { $0.value != DriveCarPlayTiles.missing })
        XCTAssertTrue(layoutRows.contains { $0.title == "Link" && $0.value == "Live" })
    }

    func testPhoneFirstReadingsKeepDashRowsWhenAdapterLive() {
        // One live car signal is enough to keep the established layout
        // sections untouched, dashes included.
        var input = phoneOnlyInput()
        input.socPercent = 89
        let sections = DriveCarPlayReadings.makePhoneFirst(input, units: us, link: "Live")
        let layoutRows = sections.dropFirst().flatMap(\.rows)
        XCTAssertTrue(layoutRows.contains { $0.value == DriveCarPlayTiles.missing })
    }

    func testMetricDiminishingReturn() {
        let tiles = DriveCarPlayTiles.makePhoneFirst(phoneOnlyInput(), units: metric)
        // At 96.6 km/h, pace is 62 min/100 km; +10 saves about 5.8, reads 6.
        XCTAssertEqual(tiles.first { $0.kind == .pace }?.value, "62")
        XCTAssertEqual(tiles.first { $0.kind == .diminishingReturn }?.value, "6")
    }

    // MARK: 0–60 timer tile

    private func at(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    private func feed(_ timer: inout ZeroToSixtyTimer, _ samples: [(Double, Double?)]) {
        for (t, kph) in samples {
            timer.add(speedKph: kph, at: at(t))
        }
    }

    /// Standstill confirmed at t=0...1; nothing launched yet.
    private func armedTimer() -> ZeroToSixtyTimer {
        var timer = ZeroToSixtyTimer()
        feed(&timer, [(0, 0), (1, 0)])
        return timer
    }

    /// Launched at t=2; the interpolated start is t=1.1, so at t=3 the
    /// live clock reads 1.9 s.
    private func runningTimer() -> ZeroToSixtyTimer {
        var timer = armedTimer()
        feed(&timer, [(2, 20), (3, 45)])
        return timer
    }

    /// The clean launch from the timer's own tests: ≈4.056 s.
    private func finishedTimer() -> ZeroToSixtyTimer {
        var timer = ZeroToSixtyTimer()
        feed(&timer, [(0, 0), (1, 0), (2, 20), (3, 45), (4, 70), (5, 95), (6, 105)])
        return timer
    }

    private func timerInput(_ timer: ZeroToSixtyTimer?, now: Date? = nil) -> DriveCarPlayTileInputs {
        var input = phoneOnlyInput()
        input.zeroToSixty = timer
        input.zeroToSixtyNow = now
        return input
    }

    func testZeroToSixtyTileAbsentWithoutTimer() {
        let tiles = DriveCarPlayTiles.makePhoneFirst(phoneOnlyInput(), units: us)
        XCTAssertFalse(tiles.contains { $0.kind == .zeroToSixty })
    }

    func testZeroToSixtyTileWaitsForSignal() {
        // A fresh timer has seen no speed signal: the phone-first builder
        // drops the tile, and the tile itself is the not-read state —
        // dashes, no gauge, never a placeholder time.
        let tiles = DriveCarPlayTiles.makePhoneFirst(timerInput(ZeroToSixtyTimer()), units: us)
        XCTAssertFalse(tiles.contains { $0.kind == .zeroToSixty })
        let tile = DriveCarPlayTiles.zeroToSixty(timerInput(ZeroToSixtyTimer()))
        XCTAssertEqual(tile.value, DriveCarPlayTiles.missing)
        XCTAssertNil(tile.gauge)
        XCTAssertEqual(tile.note, "Waiting for speed")
    }

    func testZeroToSixtyPlannerGate() {
        let idle = DriveTilePlanner.orderedKinds(for: DriveSignalSet(gpsSpeedKph: 50))
        XCTAssertFalse(idle.contains(.zeroToSixty))
        let active = DriveTilePlanner.orderedKinds(for: DriveSignalSet(gpsSpeedKph: 50, zeroToSixtyActive: true))
        XCTAssertTrue(active.contains(.zeroToSixty))
        // It sits with the other timing tiles, right after pace.
        XCTAssertEqual(active.firstIndex(of: .zeroToSixty), active.firstIndex(of: .pace).map { $0 + 1 })
    }

    func testZeroToSixtyTileArmedReadsReady() {
        let tiles = DriveCarPlayTiles.makePhoneFirst(timerInput(armedTimer()), units: us)
        let tile = tiles.first { $0.kind == .zeroToSixty }
        XCTAssertNotNil(tile)
        XCTAssertEqual(tile?.value, "READY")
        XCTAssertEqual(tile?.unit, "")
        XCTAssertEqual(tile?.note, "At a standstill")
        XCTAssertEqual(tile?.gauge, .symbol)
    }

    func testZeroToSixtyTileRunningShowsLiveClock() {
        let tiles = DriveCarPlayTiles.makePhoneFirst(timerInput(runningTimer(), now: at(3)), units: us)
        let tile = tiles.first { $0.kind == .zeroToSixty }
        XCTAssertNotNil(tile)
        XCTAssertEqual(tile?.value, "1.9")
        XCTAssertEqual(tile?.unit, "s")
        XCTAssertEqual(tile?.note, "Timing to 60")
    }

    func testZeroToSixtyTileFinishedShowsLastRun() {
        let tiles = DriveCarPlayTiles.makePhoneFirst(timerInput(finishedTimer()), units: us)
        let tile = tiles.first { $0.kind == .zeroToSixty }
        XCTAssertNotNil(tile)
        XCTAssertEqual(tile?.value, "4.1")
        XCTAssertEqual(tile?.unit, "s")
        XCTAssertEqual(tile?.note, "Last run")
        XCTAssertEqual(tile?.readouts.map(\.label), ["LAST", "BEST", "RUNS"])
        XCTAssertEqual(tile?.readouts.map(\.value), ["4.1 s", "4.1 s", "1"])
    }

    func testZeroToSixtyTileFinishedShowsBestAcrossRuns() {
        var timer = finishedTimer()
        // Stop, re-arm, then a slower second launch (≈5.056 s).
        feed(&timer, [(7, 60), (8, 0), (9, 0), (10, 20), (11, 40), (12, 60), (13, 80), (14, 95), (15, 105)])
        XCTAssertEqual(timer.phase, .finished)
        XCTAssertEqual(timer.completedRuns, 2)
        let tiles = DriveCarPlayTiles.makePhoneFirst(timerInput(timer), units: us)
        let tile = tiles.first { $0.kind == .zeroToSixty }
        XCTAssertEqual(tile?.value, "5.1")
        XCTAssertEqual(tile?.note, "Best 4.1 s")
        XCTAssertEqual(tile?.readouts.map(\.value), ["5.1 s", "4.1 s", "2"])
    }

    func testZeroToSixtyReadingsRow() {
        let sections = DriveCarPlayReadings.makePhoneFirst(timerInput(finishedTimer()), units: us, link: "Live")
        let row = sections.first?.rows.first { $0.title == "0–60 timer" }
        XCTAssertNotNil(row)
        XCTAssertEqual(row?.value, "4.1 s")
        XCTAssertEqual(row?.detail, "Last run")
    }
}
