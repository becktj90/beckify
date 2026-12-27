import XCTest
@testable import BeckifyMath

final class LargeMotorTests: XCTestCase {
    func testTableRunsToFiveHundredHorsepower() {
        let rows: [(String, Double, Double)] = [
            ("250", 302, 242), ("300", 361, 289), ("350", 414, 336), ("400", 477, 382), ("450", 515, 412), ("500", 590, 472),
        ]
        for (hp, v460, v575) in rows {
            XCTAssertEqual(MotorFLA.lookup(horsepower: hp, voltageColumn: "460", threePhase: true), v460)
            XCTAssertEqual(MotorFLA.lookup(horsepower: hp, voltageColumn: "575", threePhase: true), v575)
            // The table lists no current for these sizes at 230 V and below.
            XCTAssertNil(MotorFLA.lookup(horsepower: hp, voltageColumn: "230", threePhase: true))
        }
        XCTAssertEqual(MotorFLA.nearestListedHorsepower(value: 350, threePhase: true), "350")
    }
}

final class TransformerStandardSizeTests: XCTestCase {
    private func pick(_ kva: Double, _ system: ElectricalSystem) throws -> Double {
        try TransformerSizing.size(
            system: system, load: .kVA(kva), primaryVolts: 480, secondaryVolts: system == .threePhase ? 208 : 240,
            continuous: false
        ).selectedKVA
    }

    func testThreePhaseNeverSuggestsASinglePhaseSize() throws {
        XCTAssertEqual(try pick(20, .threePhase), 30)
        XCTAssertEqual(try pick(35, .threePhase), 45)
        XCTAssertEqual(try pick(48, .threePhase), 75)
        XCTAssertEqual(try pick(90, .threePhase), 112.5)
        XCTAssertEqual(try pick(160, .threePhase), 225)
        XCTAssertEqual(try pick(320, .threePhase), 500)
    }

    func testSinglePhaseNeverSuggestsAThreePhaseSize() throws {
        XCTAssertEqual(try pick(28, .singlePhase), 37.5)
        XCTAssertEqual(try pick(40, .singlePhase), 50)
        XCTAssertEqual(try pick(105, .singlePhase), 167)
        XCTAssertEqual(try pick(200, .singlePhase), 250)
    }
}

/// NEC 2023 Article 220 part III and 430.24.
final class LoadWorksheetDemandTests: XCTestCase {
    private func solve(
        _ rows: [LoadWorksheetRow], _ occupancy: LoadWorksheetOccupancy = .other, largestMotorVA: Double? = nil
    ) throws -> LoadWorksheetResult {
        try LoadWorksheet.calculate(rows: rows, occupancy: occupancy, voltage: 208, phases: 3, largestMotorVA: largestMotorVA)
    }

    func testOnlyTheLargestMotorGetsTheExtraQuarter() throws {
        let r = try solve([
            LoadWorksheetRow(description: "Pump", type: .motor, vaEach: 8_000),
            LoadWorksheetRow(description: "Fans", type: .motor, quantity: 3, vaEach: 2_000),
        ])
        XCTAssertEqual(r.motorDemandVA, 14_000 + 2_000, accuracy: 1e-9)
        XCTAssertEqual(r.totalDemandVA, 16_000, accuracy: 1e-9)
    }

    func testAKnownLargestMotorSplitsALumpTotal() throws {
        let lump = [LoadWorksheetRow(description: "Motors", type: .motor, vaEach: 20_000)]
        XCTAssertEqual(try solve(lump).motorDemandVA, 25_000, accuracy: 1e-9)
        XCTAssertEqual(try solve(lump, largestMotorVA: 8_000).motorDemandVA, 22_000, accuracy: 1e-9)
        XCTAssertThrowsError(try solve(lump, largestMotorVA: 21_000))
        XCTAssertThrowsError(try solve(lump, largestMotorVA: -1))
    }

    func testReceptaclesOverTenKVACountHalf() throws {
        let row = { (va: Double) in [LoadWorksheetRow(description: "R", type: .receptacle, vaEach: va)] }
        XCTAssertEqual(try solve(row(10_000)).receptacleDemandVA, 10_000, accuracy: 1e-9)
        XCTAssertEqual(try solve(row(30_000)).receptacleDemandVA, 20_000, accuracy: 1e-9)
        XCTAssertEqual(try solve(row(30_000)).totalDemandVA, 20_000, accuracy: 1e-9)
    }

    /// 220.52: a dwelling's small-appliance and laundry circuits join the lighting before the demand factors.
    func testDwellingReceptaclesJoinTheLighting() throws {
        let r = try solve([
            LoadWorksheetRow(description: "2,000 sq ft", type: .lighting, vaEach: 6_000),
            LoadWorksheetRow(description: "Small appliance and laundry", type: .receptacle, quantity: 3, vaEach: 1_500),
        ], .dwelling)
        XCTAssertEqual(r.lightingConnectedVA, 10_500, accuracy: 1e-9)
        XCTAssertEqual(r.lightingDemandVA, 5_625, accuracy: 1e-9)
        XCTAssertEqual(r.receptacleDemandVA, 0, accuracy: 1e-9)
        XCTAssertEqual(r.totalDemandVA, 5_625, accuracy: 1e-9)
    }

    /// Table 220.45: hotels went to 60/50/35 % and hospitals lost their reduction in the 2020 edition.
    func testCurrentOccupancyFactors() {
        XCTAssertEqual(LoadWorksheet.lightingDemand(connectedVA: 120_000, occupancy: .hotel), 12_000 + 40_000 + 7_000, accuracy: 1e-9)
        XCTAssertEqual(LoadWorksheet.lightingDemand(connectedVA: 60_000, occupancy: .hospital), 60_000, accuracy: 1e-9)
        XCTAssertEqual(LoadWorksheet.lightingDemand(connectedVA: 20_000, occupancy: .warehouse), 16_250, accuracy: 1e-9)
    }

    func testCitesTheCurrentSections() throws {
        for occupancy in LoadWorksheetOccupancy.allCases {
            XCTAssertFalse(occupancy.label.contains("220.42"), occupancy.label)
        }
        XCTAssertFalse(try solve([LoadWorksheetRow(description: "L", type: .lighting, vaEach: 1)]).formula.contains("220.42"))
    }
}
