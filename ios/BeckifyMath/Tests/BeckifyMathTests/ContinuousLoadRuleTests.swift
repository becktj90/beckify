import XCTest
@testable import BeckifyMath

/// NEC 210.19(A)(1) / 215.2(A)(1): 125 % of a continuous load is checked at the terminals before derating.
/// The derated ampacity only has to carry the load itself. The two factors are never multiplied together.
final class ContinuousLoadRuleTests: XCTestCase {
    private func evaluate(
        _ size: String, load: Double, ccc: Int, insulation: ConductorTempColumn = .c90, ambientC: Double = 30
    ) throws -> AmpacityDeratingResult {
        try WireAmpacity.evaluate(AmpacityDeratingInput(
            size: size, material: .copper, insulation: insulation, termination: .c75, ambientC: ambientC,
            currentCarryingCount: ccc, continuousLoad: true, loadAmps: load
        ))
    }

    func testDeratedAmpacityOnlyHasToCarryTheLoadItself() throws {
        // #1 Cu: 90 °C 145 A × 0.8 = 116 A. Terminals allow 130 A at 75 °C, and 125 A is needed there.
        let r = try evaluate("1", load: 100, ccc: 6)
        XCTAssertEqual(r.usableTotal, 116, accuracy: 1e-9)
        XCTAssertEqual(r.requiredAmpacity ?? 0, 125, accuracy: 1e-9)
        XCTAssertEqual(r.requiredUsableAmps ?? 0, 100, accuracy: 1e-9)
        XCTAssertEqual(r.passesLoad, true)
        XCTAssertEqual(r.marginAmps ?? 0, 5, accuracy: 1e-9)
        XCTAssertEqual(r.recommendedOCPD, 125)
        XCTAssertFalse(r.warnings.contains { $0.severity == .critical })
    }

    func testTerminalsStillNeedOneHundredTwentyFivePercent() throws {
        // #2 Cu: 75 °C terminals allow 115 A, below 125 A, even with no derating.
        let r = try evaluate("2", load: 100, ccc: 3)
        XCTAssertEqual(r.passesLoad, false)
        XCTAssertEqual(r.marginAmps ?? 0, -10, accuracy: 1e-9)
        XCTAssertTrue(r.warnings.contains { $0.severity == .critical && $0.message.contains("125 A") && $0.message.contains("115 A") })
    }

    func testDeratedAmpacityBelowTheLoadFails() throws {
        // #1 Cu with 10 conductors: 145 × 0.5 = 72.5 A, below the 100 A load.
        let r = try evaluate("1", load: 100, ccc: 10)
        XCTAssertEqual(r.passesLoad, false)
        XCTAssertTrue(r.warnings.contains { $0.severity == .critical && $0.message.contains("100 A") })
    }

    func testTheConductorMustStillBeProtectedByTheDeviceTheLoadNeeds() throws {
        // #2 Cu 75 °C insulation, 115 A at the terminals. 90 A continuous needs 112.5 A there and a 125 A device.
        // Derated to 92 A, 240.4(B) stops at a 100 A device.
        let r = try evaluate("2", load: 90, ccc: 6, insulation: .c75)
        XCTAssertEqual(r.usableTotal, 92, accuracy: 1e-9)
        XCTAssertEqual(r.passesLoad, false)
        XCTAssertTrue(r.warnings.contains { $0.severity == .critical && $0.message.contains("125 A") && $0.message.contains("240.4") })
    }

    func testSelectionPicksTheSmallestSizeThatPassesBothChecks() throws {
        let pick = try WireAmpacity.selectConductor(
            loadAmps: 100, material: .copper, insulation: .c90, termination: .c75,
            currentCarryingCount: 6, continuousLoad: true
        )
        XCTAssertEqual(pick.selected.size, "1")
        XCTAssertEqual(pick.selected.recommendedOCPD, 125)
        // Published example: 45 A continuous, four current-carrying conductors, 75 °C terminals: #6 Cu.
        let small = try WireAmpacity.selectConductor(
            loadAmps: 45, material: .copper, insulation: .c90, termination: .c75,
            currentCarryingCount: 4, continuousLoad: true
        )
        XCTAssertEqual(small.selected.size, "6")
        // EC&M "Sizing Conductors, Part XVI": 39 A continuous, six conductors, 40 °C, 75 °C terminals.
        // #8 derates to 40 A, enough for the load but not for the 50 A device, so the answer is #6.
        let ecm = try WireAmpacity.selectConductor(
            loadAmps: 39, material: .copper, insulation: .c90, termination: .c75,
            ambientC: 40, currentCarryingCount: 6, continuousLoad: true
        )
        XCTAssertEqual(ecm.selected.size, "6")
        // 200 A continuous, 40 °C, four conductors. 250 kcmil passes the terminals (255 A) and the load (211 A derated),
        // but 240.4(B) stops at a 225 A device on 211 A and this load needs 250 A. 300 kcmil derates to 233 A, so 250 A is allowed.
        let feeder = try WireAmpacity.selectConductor(
            loadAmps: 200, material: .copper, insulation: .c90, termination: .c75,
            ambientC: 40, currentCarryingCount: 4, continuousLoad: true
        )
        XCTAssertEqual(feeder.selected.size, "300")
        XCTAssertEqual(feeder.selected.recommendedOCPD, 250)
    }

    func testPictureComparesUsableWithTheLoadAndNamesTheTerminalCheck() throws {
        let stack = try XCTUnwrap(DeratingStackReadout(result: try evaluate("1", load: 100, ccc: 6)))
        XCTAssertEqual(stack.designCurrent ?? 0, 100, accuracy: 1e-9)
        XCTAssertEqual(stack.verdict, .meetsRequired)
        XCTAssertTrue(stack.announcement.hasPrefix("116 A usable, 100 A required."))
        XCTAssertTrue(stack.caption.contains("Continuous load: the terminals need 125 A (125%) and allow 130 A."))
        let short = try XCTUnwrap(DeratingStackReadout(result: try evaluate("2", load: 100, ccc: 3)))
        XCTAssertEqual(short.verdict, .belowRequired)
        XCTAssertTrue(short.caption.contains("Continuous load: the terminals need 125 A (125%) but allow only 115 A."))
    }

    func testBranchCircuitToolUsesTheSameRule() throws {
        let r = try NECCircuitCalc.solve(
            fla: 100, voltage: 480, phases: 3, loadType: .continuous, oneWayFeet: 100,
            currentCarryingCount: 6
        )
        XCTAssertEqual(r.designAmps, 125, accuracy: 1e-9)
        XCTAssertEqual(r.conductorSize, "1")
        XCTAssertEqual(r.ocpdAmps, 125)
        let run = try XCTUnwrap(NECCircuitRunReadout(result: r))
        XCTAssertEqual(run.verdict, .meets)
        XCTAssertEqual(run.chipLine, "116 A usable · MEETS 100 A")
    }

    func testMotorsKeepOneHundredTwentyFivePercentAfterDerating() throws {
        // 430.22: the conductor's ampacity, derating included, is at least 125 % of table FLA.
        // 100 A × 1.25 = 125 A. #1 derates to 116 A, #1/0 to 136 A.
        let r = try NECCircuitCalc.solve(
            fla: 100, voltage: 480, phases: 3, loadType: .motor, oneWayFeet: 100,
            currentCarryingCount: 6
        )
        XCTAssertEqual(r.conductorSize, "1/0")
        XCTAssertEqual(try XCTUnwrap(NECCircuitRunReadout(result: r)).chipLine, "136 A usable · MEETS 125 A")
    }

    func testCostOptimizerOffersSizesThatPassBothChecks() throws {
        let r = try ConductorCost.optimize(ConductorCostInput(
            system: .threePhase, supplyVolts: 480, loadValue: 100, insulation: .c90, termination: .c75,
            currentCarryingCount: 6, continuousLoad: true, oneWayFeet: 100, maxParallelRuns: 1
        ))
        XCTAssertTrue(r.options.contains { $0.size == "1" })
        XCTAssertFalse(r.options.contains { $0.size == "2" })
    }
}

/// NEC 2023 Table 310.15(B)(1)(1), ambient correction from 10 °C up.
final class CoolAmbientTests: XCTestCase {
    func testEachCoolRow() {
        let rows: [(Double, Double, Double, Double)] = [
            (10, 1.29, 1.20, 1.15), (11, 1.22, 1.15, 1.12), (15, 1.22, 1.15, 1.12),
            (16, 1.15, 1.11, 1.08), (20, 1.15, 1.11, 1.08), (21, 1.08, 1.05, 1.04), (25, 1.08, 1.05, 1.04),
        ]
        for (ambient, c60, c75, c90) in rows {
            XCTAssertEqual(NECAmpacityFactors.ambientCorrectionFactor(ambientC: ambient, insulation: .c60), c60, "\(ambient)")
            XCTAssertEqual(NECAmpacityFactors.ambientCorrectionFactor(ambientC: ambient, insulation: .c75), c75, "\(ambient)")
            XCTAssertEqual(NECAmpacityFactors.ambientCorrectionFactor(ambientC: ambient, insulation: .c90), c90, "\(ambient)")
        }
    }

    func testBelowTenDegreesUsesTheTenOrLessRow() throws {
        let r = try WireAmpacity.evaluate(AmpacityDeratingInput(size: "3", material: .copper, insulation: .c75, ambientC: -20))
        XCTAssertEqual(r.ambientFactor, 1.20, accuracy: 1e-9)
        XCTAssertEqual(r.usableTotal, 100, accuracy: 1e-9) // terminals still cap it
    }
}
