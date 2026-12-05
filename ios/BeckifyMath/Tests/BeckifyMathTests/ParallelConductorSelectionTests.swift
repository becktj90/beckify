import XCTest
@testable import BeckifyMath

/// 310.10(G): paralleled conductors are 1/0 AWG and larger.
final class ParallelConductorSelectionTests: XCTestCase {

    /// Two runs used to throw on the first size tried (14 AWG is not eligible), so parallel selection never succeeded.
    func testSelectionWithTwoRunsSkipsIneligibleSizes() throws {
        // 400 A over two runs = 200 A each: 3/0 Cu at 75 °C is exactly 200 A.
        let pick = try WireAmpacity.selectConductor(
            loadAmps: 400, material: .copper, insulation: .c75, termination: .c75, parallelRuns: 2
        )
        XCTAssertEqual(pick.selected.size, "3/0")
        XCTAssertEqual(pick.selected.usableTotal, 400, accuracy: 1e-9)
        XCTAssertEqual(pick.parallelRuns, 2)
    }

    func testSmallLoadWithTwoRunsStartsAt1_0() throws {
        // 40 A split over two runs would fit 8 AWG each, but paralleled 8 AWG is not permitted.
        let pick = try WireAmpacity.selectConductor(
            loadAmps: 40, material: .copper, insulation: .c75, termination: .c75, parallelRuns: 2
        )
        XCTAssertEqual(pick.selected.size, "1/0")
    }

    func testSingleRunSelectionIsUnchanged() throws {
        let pick = try WireAmpacity.selectConductor(
            loadAmps: 40, material: .copper, insulation: .c75, termination: .c75, parallelRuns: 1
        )
        XCTAssertEqual(pick.selected.size, "8")
    }

    /// With two runs the recommendation must never be a pair of conductors below 1/0.
    func testVoltageDropRecommendationNeverParallelsSmallConductors() throws {
        let r = try VoltageDropSizing.calculate(VoltageDropSizingInput(
            system: .threePhase,
            supplyVolts: 480,
            current: 20,
            oneWayFeet: 150,
            size: "1/0",
            material: .copper,
            parallelRuns: 2
        ))
        let recommended = try XCTUnwrap(r.recommendedSize)
        let vdMin = try XCTUnwrap(r.voltageDropMinimumSize)
        let ampMin = try XCTUnwrap(r.ampacityMinimumSize)
        XCTAssertTrue(WireAmpacity.isParallelEligible(size: recommended), "recommended \(recommended)")
        XCTAssertTrue(WireAmpacity.isParallelEligible(size: vdMin), "vdMin \(vdMin)")
        XCTAssertTrue(WireAmpacity.isParallelEligible(size: ampMin), "ampMin \(ampMin)")
        XCTAssertEqual(ampMin, "1/0")
        XCTAssertTrue(r.candidates.allSatisfy { WireAmpacity.isParallelEligible(size: $0.size) })
    }

    func testVoltageDropRecommendationUnchangedForSingleRun() throws {
        let r = try VoltageDropSizing.calculate(VoltageDropSizingInput(
            system: .threePhase, supplyVolts: 480, current: 20, oneWayFeet: 150, size: "10", material: .copper
        ))
        XCTAssertEqual(r.candidates.first?.size, "14")
    }
}
