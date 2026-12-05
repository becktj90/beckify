import XCTest
@testable import BeckifyMath

/// 110.14(C)(1): loads of 100 A or less default to the 60 °C termination column unless the equipment is
/// listed for 75 °C. Over 100 A uses 75 °C. Motor branches keep 75 °C (Design B/C/D, (C)(1)(a)(4)).
///
/// Table 310.16 copper, 60 / 75 °C: 14 15/20, 12 20/25, 10 30/35, 8 40/50, 6 55/65, 4 70/85,
/// 3 85/100, 2 95/115, 1 110/130, 1/0 125/150, 3/0 165/200.
final class TerminationDefaultTests: XCTestCase {

    // MARK: Helper

    func testHelperBoundaryAtOneHundredAmps() {
        XCTAssertEqual(WireAmpacity.defaultTermination(loadAmps: 15), .c60)
        XCTAssertEqual(WireAmpacity.defaultTermination(loadAmps: 100), .c60)
        XCTAssertEqual(WireAmpacity.defaultTermination(loadAmps: 100.1), .c75)
        XCTAssertEqual(WireAmpacity.defaultTermination(loadAmps: 400), .c75)
    }

    func testHelperUses75WhenEquipmentIsMarked() {
        XCTAssertEqual(WireAmpacity.defaultTermination(loadAmps: 15, equipmentMarked75C: true), .c75)
        XCTAssertEqual(WireAmpacity.defaultTermination(loadAmps: 100, equipmentMarked75C: true), .c75)
        XCTAssertEqual(WireAmpacity.defaultTermination(loadAmps: 150, equipmentMarked75C: true), .c75)
    }

    // MARK: NEC Circuit

    private func circuit(
        _ fla: Double,
        _ loadType: NECCircuitLoadType = .noncontinuous,
        marked: Bool = false,
        termination: ConductorTempColumn? = nil
    ) throws -> NECCircuitResult {
        try NECCircuitCalc.solve(
            fla: fla, voltage: 240, phases: 1, loadType: loadType, oneWayFeet: 50,
            termination: termination, equipmentMarked75C: marked
        )
    }

    func testFortyFiveAmpLoadMovesFrom8AWGTo6AWG() throws {
        let r = try circuit(45)
        XCTAssertEqual(r.termination, .c60)
        XCTAssertEqual(r.conductorSize, "6")
        XCTAssertEqual(r.deratedAmpacity, 55, accuracy: 1e-9)
        XCTAssertEqual(r.ocpdAmps, 45)

        let marked = try circuit(45, marked: true)
        XCTAssertEqual(marked.termination, .c75)
        XCTAssertEqual(marked.conductorSize, "8")
        XCTAssertEqual(marked.deratedAmpacity, 50, accuracy: 1e-9)
        XCTAssertEqual(marked.ocpdAmps, 45)
    }

    /// 10 AWG Cu carries 33 A at 75 °C (35 A) but not at 60 °C (30 A). The NEC Circuit answer is 8 AWG
    /// either way, because 240.4(D) caps 10 AWG at a 30 A device and 33 A needs 35 A.
    func testThirtyThreeAmpLoadIs8AWGAtBothColumnsWithDifferentUsableAmpacity() throws {
        let r = try circuit(33)
        XCTAssertEqual(r.conductorSize, "8")
        XCTAssertEqual(r.deratedAmpacity, 40, accuracy: 1e-9)
        XCTAssertEqual(r.ocpdAmps, 35)

        let marked = try circuit(33, marked: true)
        XCTAssertEqual(marked.conductorSize, "8")
        XCTAssertEqual(marked.deratedAmpacity, 50, accuracy: 1e-9)
        XCTAssertEqual(marked.ocpdAmps, 35)
    }

    func testThirtyThreeAmpAmpacityOnlyPickDiffersByColumn() throws {
        let at60 = try WireAmpacity.selectConductor(loadAmps: 33, material: .copper, termination: .c60)
        XCTAssertEqual(at60.selected.size, "8")
        XCTAssertEqual(at60.selected.usableTotal, 40, accuracy: 1e-9)
        let at75 = try WireAmpacity.selectConductor(loadAmps: 33, material: .copper, termination: .c75)
        XCTAssertEqual(at75.selected.size, "10")
        XCTAssertEqual(at75.selected.usableTotal, 35, accuracy: 1e-9)
    }

    /// The column follows the design current (FLA × 1.25 here), not the FLA.
    func testDesignCurrentSelectsTheColumn() throws {
        let atLimit = try circuit(80, .continuous) // design 100 A
        XCTAssertEqual(atLimit.termination, .c60)
        XCTAssertEqual(atLimit.conductorSize, "1")
        XCTAssertEqual(atLimit.deratedAmpacity, 110, accuracy: 1e-9)
        XCTAssertEqual(atLimit.ocpdAmps, 100)

        let marked = try circuit(80, .continuous, marked: true)
        XCTAssertEqual(marked.conductorSize, "3")
        XCTAssertEqual(marked.deratedAmpacity, 100, accuracy: 1e-9)

        let over = try circuit(81, .continuous) // FLA under 100 A, design 101.25 A
        XCTAssertEqual(over.termination, .c75)
        XCTAssertEqual(over.conductorSize, "2")
        XCTAssertEqual(over.ocpdAmps, 110)
    }

    func testOneHundredFiftyAmpLoadKeeps75() throws {
        let r = try circuit(150)
        XCTAssertEqual(r.termination, .c75)
        XCTAssertEqual(r.conductorSize, "1/0")
        XCTAssertEqual(r.deratedAmpacity, 150, accuracy: 1e-9)
        XCTAssertEqual(r.ocpdAmps, 150)
    }

    func testMotorLoadTypeKeeps75() throws {
        // 40 A FLA → 50 A conductor basis. 8 AWG at 75 °C. At 60 °C it would be 6 AWG.
        let r = try circuit(40, .motor)
        XCTAssertEqual(r.termination, .c75)
        XCTAssertEqual(r.conductorSize, "8")
        XCTAssertEqual(r.deratedAmpacity, 50, accuracy: 1e-9)
        XCTAssertEqual(r.ocpdAmps, 100)
    }

    func testExplicitTerminationWins() throws {
        let forced60 = try circuit(150, marked: true, termination: .c60)
        XCTAssertEqual(forced60.termination, .c60)
        XCTAssertEqual(forced60.conductorSize, "3/0")
        XCTAssertEqual(forced60.deratedAmpacity, 165, accuracy: 1e-9)

        let forced75 = try circuit(45, termination: .c75)
        XCTAssertEqual(forced75.termination, .c75)
        XCTAssertEqual(forced75.conductorSize, "8")

        let motor60 = try circuit(40, .motor, termination: .c60)
        XCTAssertEqual(motor60.conductorSize, "6")
    }

    func testFormulaNamesTheColumnUsed() throws {
        XCTAssertTrue(try circuit(45).formula.contains("60 °C termination"))
        XCTAssertTrue(try circuit(150).formula.contains("75 °C termination"))
    }

    // MARK: Heaters

    private func heater(_ watts: Double, marked: Bool = false) throws -> HeaterElectricalResult {
        try HeaterDesign.electrical(totalWatts: watts, lineVolts: 240, phase: .single, equipmentMarked75C: marked)
    }

    func testHeater50AmpDesignMovesFrom8AWGTo6AWG() throws {
        // 9,600 W at 240 V → 40 A line, 50 A design.
        let r = try heater(9600)
        XCTAssertEqual(r.designAmps, 50, accuracy: 1e-9)
        XCTAssertEqual(r.termination, .c60)
        XCTAssertEqual(r.suggestedConductorSize, "6")
        XCTAssertEqual(r.suggestedOCPD, 50)

        let marked = try heater(9600, marked: true)
        XCTAssertEqual(marked.termination, .c75)
        XCTAssertEqual(marked.suggestedConductorSize, "8")
        XCTAssertEqual(marked.suggestedOCPD, 50)
    }

    func testHeaterAtExactly100AmpDesignUses60() throws {
        // 19,200 W at 240 V → 80 A line, 100 A design.
        let r = try heater(19_200)
        XCTAssertEqual(r.termination, .c60)
        XCTAssertEqual(r.suggestedConductorSize, "1")
        XCTAssertEqual(r.suggestedOCPD, 100)

        let marked = try heater(19_200, marked: true)
        XCTAssertEqual(marked.suggestedConductorSize, "3")
        XCTAssertEqual(marked.suggestedOCPD, 100)
    }

    func testHeaterColumnFollowsDesignCurrentAbove100() throws {
        // 24,000 W at 240 V → 100 A line, 125 A design.
        let r = try heater(24_000)
        XCTAssertEqual(r.termination, .c75)
        XCTAssertEqual(r.suggestedConductorSize, "1")
        XCTAssertEqual(r.suggestedOCPD, 125)
    }
}
