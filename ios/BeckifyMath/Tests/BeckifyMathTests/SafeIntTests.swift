import XCTest
@testable import BeckifyMath

/// `Int(Double)` traps on NaN, infinity and anything past `Int.max`. These tests pin the
/// crash-proof conversions the calculators use for typed input.
final class SafeIntTests: XCTestCase {

    func testOrdinaryValuesMatchTheStandardLibrary() {
        XCTAssertEqual(SafeInt.value(2.9), 2)
        XCTAssertEqual(SafeInt.value(-2.9), -2)
        XCTAssertEqual(SafeInt.rounded(2.5), 3)
        XCTAssertEqual(SafeInt.rounded(-2.5), -3)
        XCTAssertEqual(SafeInt.rounded(14.4), 14)
        XCTAssertEqual(SafeInt.ceiling(2.1), 3)
        XCTAssertEqual(SafeInt.floor(2.9), 2)
        XCTAssertEqual(SafeInt.value(0), 0)
    }

    func testHugeAndNonFiniteValuesSaturateInsteadOfTrapping() {
        XCTAssertEqual(SafeInt.value(1e19), SafeInt.limit)
        XCTAssertEqual(SafeInt.value(1e300), SafeInt.limit)
        XCTAssertEqual(SafeInt.value(-1e19), -SafeInt.limit)
        XCTAssertEqual(SafeInt.value(.infinity), SafeInt.limit)
        XCTAssertEqual(SafeInt.value(-.infinity), -SafeInt.limit)
        XCTAssertEqual(SafeInt.value(.nan), 0)
        XCTAssertEqual(SafeInt.rounded(1e30), SafeInt.limit)
        XCTAssertEqual(SafeInt.ceiling(1e30), SafeInt.limit)
        XCTAssertEqual(SafeInt.floor(-1e30), -SafeInt.limit)
        // Two clamped values can still be multiplied without overflow.
        XCTAssertNoThrow(SafeInt.value(1e30) * SafeInt.value(1e30) / SafeInt.limit)
    }

    func testDisplayTextNeverChangesMagnitude() {
        XCTAssertEqual(SafeInt.wholeText(1e10), "10000000000")
        XCTAssertEqual(SafeInt.wholeText(-2.5), "-3")
        XCTAssertEqual(SafeInt.wholeText(14.4), "14")
        XCTAssertEqual(SafeInt.wholeText(1e30), "1e+30")
        XCTAssertEqual(SafeInt.wholeText(1000123456789012), "1000123456789012")
        XCTAssertEqual(SafeInt.wholeText(1e18), "1000000000000000000")
        XCTAssertEqual(SafeInt.wholeText(1e20), "100000000000000000000")
        XCTAssertEqual(SafeInt.wholeText(.nan), "—")
        XCTAssertEqual(SafeInt.wholeText(.infinity), "—")
        // Large whole coefficients in a transfer function must print as typed, not saturate.
        XCTAssertEqual(ControlSystems.formatPolynomial([1e10, 1]), "10000000000 s + 1")
    }

    // MARK: - The typed-input paths that used to trap

    func testFlexibleCableStoredBadCountDoesNotCrashSizeList() {
        let ccc = SafeInt.value(1e19)
        let family = FlexibleCableFamily.allCases[0]
        _ = FlexibleCableAmpacity.sizes(for: family, currentCarryingCount: ccc)
        let input = FlexibleCableAmpacityInput(
            family: family,
            size: "12",
            conductorCount: 3,
            currentCarryingCount: ccc
        )
        XCTAssertThrowsError(try FlexibleCableAmpacity.evaluate(input))
    }

    func testSolarPanelOverrideOfAHugeNumberIsRejectedNotCrashedOrTruncated() {
        XCTAssertThrowsError(try SolarDesign.size(
            scale: .residential,
            latitudeDegrees: 40,
            dailyLoadKwh: 30,
            peakSunHours: 4.5,
            panelWatts: 400,
            tiltDegrees: 35,
            azimuthDegrees: 180,
            panelCountOverride: 1e30
        )) { error in
            guard case CalcError.outOfRange = error else { return XCTFail("expected outOfRange, got \(error)") }
        }
    }

    func testSolarTinyPanelWattageIsRejectedInsteadOfReturningAnUndersizedArray() {
        XCTAssertThrowsError(try SolarDesign.size(
            scale: .residential,
            latitudeDegrees: 40,
            dailyLoadKwh: 30,
            peakSunHours: 4.5,
            panelWatts: 1e-300,
            tiltDegrees: 35,
            azimuthDegrees: 180
        )) { error in
            guard case CalcError.outOfRange = error else { return XCTFail("expected outOfRange, got \(error)") }
        }
        // A normal system still sizes.
        XCTAssertNoThrow(try SolarDesign.size(
            scale: .residential, latitudeDegrees: 40, dailyLoadKwh: 30, peakSunHours: 4.5,
            panelWatts: 400, tiltDegrees: 35, azimuthDegrees: 180
        ))
    }

    func testCountHelperRejectsInsteadOfClamping() throws {
        XCTAssertEqual(try SafeInt.count(nil, name: "Runs", max: 100), 0)
        XCTAssertEqual(try SafeInt.count(.nan, name: "Runs", max: 100), 0)
        XCTAssertEqual(try SafeInt.count(2.9, name: "Runs", max: 100), 2)
        XCTAssertEqual(try SafeInt.count(100, name: "Runs", max: 100), 100)
        XCTAssertThrowsError(try SafeInt.count(101, name: "Runs", max: 100))
        XCTAssertThrowsError(try SafeInt.count(1e19, name: "Runs", max: 100))
        XCTAssertThrowsError(try SafeInt.count(.infinity, name: "Runs", max: 100))
    }

    func testHugeMaxParallelRunsIsRejectedBeforeTheSearch() {
        let input = ConductorCostInput(
            system: .threePhase,
            supplyVolts: 480,
            loadValue: 100,
            loadUnit: .amps,
            oneWayFeet: 100,
            maxParallelRuns: 101
        )
        XCTAssertThrowsError(try ConductorCost.optimize(input))
    }

    func testSolenoidTurnsAboveTheLimitAreRejected() {
        XCTAssertThrowsError(try SolenoidDesign.packing(
            turns: SolenoidDesign.maximumTurns + 1, lengthM: 0.1, meanRadiusM: 0.01, awg: 24
        ))
    }

    func testStatisticsDensityAtAHugeXDoesNotCrashOrHang() {
        let poisson = DistributionSpec(family: .poisson, lambda: 4)
        XCTAssertEqual(StatisticsMath.density(1e30, spec: poisson), 0, accuracy: 0)
        XCTAssertEqual(StatisticsMath.density(.nan, spec: poisson), 0, accuracy: 0)
        let binomial = DistributionSpec(family: .binomial, trials: 10, successProbability: 0.3)
        XCTAssertEqual(StatisticsMath.density(1e30, spec: binomial), 0, accuracy: 0)
        XCTAssertEqual(StatisticsMath.density(-1e30, spec: binomial), 0, accuracy: 0)
    }

    func testSprocketSetupRejectsHugeToothCounts() {
        XCTAssertNil(SprocketGeometry.setup(driveTeeth: 1e30, drivenTeeth: 40, chain: SprocketChains.all[0]))
        XCTAssertNil(SprocketGeometry.setup(driveTeeth: 17, drivenTeeth: -1e30, chain: SprocketChains.all[0]))
    }

    func testConduitMaximumIdenticalCountWithTinyConductorDoesNotCrash() {
        XCTAssertEqual(
            ConduitCrossSection.maximumIdenticalCount(conductorArea: 1e-300, racewayArea: 1.0, nipple: true),
            SafeInt.limit
        )
        XCTAssertEqual(
            ConduitCrossSection.maximumIdenticalCount(conductorArea: 1e-300, racewayArea: 1.0, nipple: false),
            SafeInt.limit
        )
    }

    func testCableScheduleRefusesAnAbsurdQuantityInsteadOfFreezing() {
        let lines = [CableScheduleLineInput(typeId: "PWR-4C-12", quantity: SafeInt.value(1e19))]
        XCTAssertThrowsError(try CableSchedule.generate(lines: lines)) { error in
            guard case CalcError.outOfRange = error else { return XCTFail("expected outOfRange, got \(error)") }
        }
        let ok = [CableScheduleLineInput(typeId: "PWR-4C-12", quantity: CableSchedule.maximumCables)]
        XCTAssertEqual(try CableSchedule.generate(lines: ok).rows.count, CableSchedule.maximumCables)
    }

    func testMotorRPMMessageWithAHugeRPMDoesNotCrash() {
        // The over-synchronous-speed message prints both speeds as whole numbers.
        XCTAssertThrowsError(try MotorSpeed.slip(frequency: 60, poles: 4, nameplateRPM: 1e30))
    }
}
