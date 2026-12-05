import XCTest
@testable import BeckifyMath

/// A suggested conductor and the device that protects it are chosen together:
/// 240.4(D) small-conductor limits, 240.4(B)(3) 800 A next-size-up ceiling, 240.4(C) above 800 A.
final class WireProtectionLimitsTests: XCTestCase {

    // MARK: 240.4(D) — NEC Circuit

    /// 12.8 A continuous → 16 A design. 14 AWG Cu (20 A at 75 °C) carries it, but its device is capped at 15 A
    /// and 16 A needs a 20 A device, so the tool must move to 12 AWG (20 A device allowed).
    func testContinuousLoadNeverPairs14AWGWithA20AmpDevice() throws {
        // Marked 75 °C so ampacity alone would allow 14 AWG; at 60 °C it would not reach the 240.4(D) check.
        let r = try NECCircuitCalc.solve(
            fla: 12.8, voltage: 240, phases: 1, loadType: .continuous, oneWayFeet: 50, equipmentMarked75C: true
        )
        XCTAssertEqual(r.conductorSize, "12")
        XCTAssertEqual(r.ocpdAmps, 20)
    }

    /// 20.5 A noncontinuous needs a 25 A device; 12 AWG Cu is capped at 20 A, so the answer is 10 AWG (30 A cap).
    func testNoncontinuousLoadNeverPairs12AWGWithA25AmpDevice() throws {
        let r = try NECCircuitCalc.solve(
            fla: 20.5, voltage: 240, phases: 1, loadType: .noncontinuous, oneWayFeet: 50, equipmentMarked75C: true
        )
        XCTAssertEqual(r.conductorSize, "10")
        XCTAssertEqual(r.ocpdAmps, 25)
    }

    func testLoadsThatAlreadyFitKeepTheirSmallerConductor() throws {
        // 12 A noncontinuous: 14 AWG (15 A at 60 °C) with a 15 A device is valid and stays.
        let r = try NECCircuitCalc.solve(fla: 12, voltage: 240, phases: 1, loadType: .noncontinuous, oneWayFeet: 50)
        XCTAssertEqual(r.conductorSize, "14")
        XCTAssertEqual(r.ocpdAmps, 15)
    }

    func testAluminumSmallConductorLimitsApply() throws {
        // 15.5 A noncontinuous needs a 20 A device. 12 AWG Al is capped at 15 A, so 10 AWG Al (25 A cap).
        let r = try NECCircuitCalc.solve(
            fla: 15.5, voltage: 240, phases: 1, loadType: .noncontinuous, oneWayFeet: 50, material: .aluminum,
            equipmentMarked75C: true
        )
        XCTAssertEqual(r.conductorSize, "10")
        XCTAssertEqual(r.ocpdAmps, 20)
    }

    func testMotorCircuitsKeep430_52Behaviour() throws {
        // 240.4(G): the 250% inverse-time device on a motor circuit is not limited by 240.4(D).
        let r = try NECCircuitCalc.solve(fla: 7.6, voltage: 230, phases: 1, loadType: .motor, oneWayFeet: 50)
        XCTAssertEqual(r.ocpdAmps, 20) // 7.6 × 2.5 = 19 → 20 A
        XCTAssertEqual(r.conductorSize, "14")
    }

    // MARK: 240.4(D) — heaters

    func testHeaterDesignOf18AmpsGets12AWGNot14AWGOnA20AmpDevice() throws {
        // 3,456 W at 240 V 1Φ → 14.4 A line, 18 A design (125%).
        let r = try HeaterDesign.electrical(totalWatts: 3456, lineVolts: 240, phase: .single, equipmentMarked75C: true)
        XCTAssertEqual(r.designAmps, 18, accuracy: 1e-9)
        XCTAssertEqual(r.suggestedConductorSize, "12")
        XCTAssertEqual(r.suggestedOCPD, 20)
    }

    // MARK: 240.4(B)(3) / 240.4(C) — device ratings

    func testDeviceMayNotExceedAmpacityWhenAmpacityIsAlreadyAStandardRating() throws {
        // 3/0 Cu at 75 °C is 200 A (a standard rating). A 250 A load fails the conductor, and the tool must
        // not answer with a 250 A device.
        let r = try WireAmpacity.evaluate(AmpacityDeratingInput(
            size: "3/0", material: .copper, insulation: .c75, termination: .c75, loadAmps: 250
        ))
        XCTAssertEqual(r.usableTotal, 200, accuracy: 1e-9)
        XCTAssertEqual(r.passesLoad, false)
        XCTAssertEqual(r.recommendedOCPD, 200)
    }

    func testNextSizeUpIsNotOfferedAbove800Amps() throws {
        // Three parallel 500 kcmil Cu at 75 °C = 3 × 380 = 1,140 A, between the 1,000 and 1,200 A ratings.
        let r = try WireAmpacity.evaluate(AmpacityDeratingInput(
            size: "500", material: .copper, insulation: .c75, termination: .c75,
            parallelRuns: 3, loadAmps: 1_100
        ))
        XCTAssertEqual(r.usableTotal, 1_140, accuracy: 1e-9)
        XCTAssertFalse(r.nextSizeUpAllowed)
        XCTAssertEqual(r.recommendedOCPD, 1_000)
        XCTAssertEqual(r.passesLoad, true)
        // A 1,200 A device is over the 240.4(C) limit for this conductor.
        let over = try WireAmpacity.evaluate(AmpacityDeratingInput(
            size: "500", material: .copper, insulation: .c75, termination: .c75,
            parallelRuns: 3, loadAmps: 1_100, ocpdAmps: 1_200
        ))
        XCTAssertEqual(over.ocpdOK, false)
    }

    func testNextSizeUpStillAllowedAtOrBelow800Amps() throws {
        // 350 kcmil Cu at 75 °C is 310 A, between the 300 and 350 A ratings, so the next size up (350 A)
        // is allowed (240.4(B)) and the device is still under 800 A.
        let r = try WireAmpacity.evaluate(AmpacityDeratingInput(
            size: "350", material: .copper, insulation: .c75, termination: .c75, loadAmps: 305
        ))
        XCTAssertEqual(r.usableTotal, 310, accuracy: 1e-9)
        XCTAssertTrue(r.nextSizeUpAllowed)
        XCTAssertEqual(r.recommendedOCPD, 350)
    }

    // MARK: Branch helper uses the same ceiling as `evaluate`

    func testBranchHelperNeverPairsADeviceAboveTheConductorsStandardRating() throws {
        // 200 A load with a 250 A device basis: 3/0 Cu (200 A, a standard rating) may not take 250 A.
        let pick = try WireAmpacity.selectBranchConductor(
            loadAmps: 200, ocpdBasisAmps: 250, material: .copper, insulation: .c75, termination: .c75
        )
        // 4/0 Cu is 230 A, not a standard rating, so 240.4(B) allows the next size up (250 A).
        XCTAssertEqual(pick.selection.selected.size, "4/0")
        XCTAssertEqual(pick.ocpdAmps, 250)
        XCTAssertTrue(pick.upsizedForProtection)
    }

    func testBranchHelperThrowsInsteadOfReturningAnUnprotectablePair() {
        // 500 A load with a 900 A device basis: 1000 kcmil Cu (545 A) cannot carry a 1,000 A device (240.4(C)).
        XCTAssertThrowsError(try WireAmpacity.selectBranchConductor(
            loadAmps: 500, ocpdBasisAmps: 900, material: .copper, insulation: .c75, termination: .c75
        )) { error in
            guard case CalcError.notListed = error else { return XCTFail("expected notListed, got \(error)") }
        }
    }

    func testUnlistedMinimumSizeIsRejected() {
        XCTAssertThrowsError(try WireAmpacity.selectConductor(
            loadAmps: 5, material: .copper, minimumSize: "1500"
        )) { error in
            guard case CalcError.notListed = error else { return XCTFail("expected notListed, got \(error)") }
        }
    }

    func testBranchHelperRejectsNonPositiveOrNonFiniteDeviceBasis() {
        for basis in [0.0, -20.0, Double.nan, Double.infinity] {
            XCTAssertThrowsError(try WireAmpacity.selectBranchConductor(
                loadAmps: 20, ocpdBasisAmps: basis, material: .copper
            ), "basis \(basis)")
        }
    }

    func testWarnsWhenLargestPermittedDeviceIsBelowTheLoadsStandardRating() throws {
        // 1,100 A load on 3 × 500 kcmil (1,140 A): passes ampacity, but 240.4(C) caps the device at 1,000 A while the
        // load's next standard rating is 1,200 A. The result must say so instead of passing quietly.
        let r = try WireAmpacity.evaluate(AmpacityDeratingInput(
            size: "500", material: .copper, insulation: .c75, termination: .c75,
            parallelRuns: 3, loadAmps: 1_100
        ))
        XCTAssertEqual(r.passesLoad, true)
        XCTAssertEqual(r.recommendedOCPD, 1_000)
        XCTAssertTrue(r.warnings.contains { $0.severity == .caution && $0.message.contains("1200 A") })
        // A load whose rating the conductor can carry gets no such warning.
        let ok = try WireAmpacity.evaluate(AmpacityDeratingInput(
            size: "500", material: .copper, insulation: .c75, termination: .c75, loadAmps: 300
        ))
        XCTAssertFalse(ok.warnings.contains { $0.message.contains("largest device this conductor may carry") })
    }
}
