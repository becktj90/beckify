import XCTest
@testable import BeckifyMath

/// Loops with answers known from the textbook, so the lab cannot call an unstable loop comfortable.
final class ControlLoopTruthTests: XCTestCase {
    /// K / (s(s+1)(s+2)): phase reaches −180° at √2 rad/s, where the gain is K/6. Unstable above K = 6.
    private func threePole(_ k: Double) throws -> ControlBodeResult {
        try ControlSystems.bodeAnalysis(plant: ControlTransferFunction(numerator: [1], denominator: [1, 3, 2, 0]), loopGain: k)
    }

    func testGainMarginIsFoundWhenPhasePassesMinus180() throws {
        for k in [1.0, 3, 5, 8, 20] {
            let bode = try threePole(k)
            XCTAssertEqual(try XCTUnwrap(bode.margins.gainMarginDb, "K = \(k)"), 20 * log10(6 / k), accuracy: 0.1, "K = \(k)")
            XCTAssertEqual(try XCTUnwrap(bode.margins.phaseCrossover), sqrt(2), accuracy: 0.02)
        }
    }

    func testAnUnstableLoopHasNegativeMarginsAndSaysSo() throws {
        for k in [8.0, 20, 60] {
            let bode = try threePole(k)
            XCTAssertFalse(bode.closedLoopStable)
            XCTAssertLessThan(try XCTUnwrap(bode.margins.phaseMarginDeg), 0, "K = \(k)")
            XCTAssertTrue(bode.relativeStability.contains("unstable"), bode.relativeStability)
        }
        XCTAssertFalse(try threePole(3).relativeStability.contains("unstable"))
    }

    /// 1/(s − 1) needs K above 1. Its phase margin alone cannot tell, so the poles decide.
    func testPolesDecideWhenTheMarginLooksFine() throws {
        let runaway = try ControlSystems.bodeAnalysis(plant: ControlTransferFunction(numerator: [1], denominator: [1, -1]), loopGain: 0.5)
        XCTAssertFalse(runaway.closedLoopStable)
        XCTAssertTrue(runaway.relativeStability.contains("unstable"), runaway.relativeStability)
    }

    /// The phase line falls smoothly from −90° to −270°. A jump to +180° is only how atan2 counts.
    func testPhaseLineHasNoJump() throws {
        let phase = try threePole(1).phase.map(\.y)
        XCTAssertEqual(try XCTUnwrap(phase.first), -90, accuracy: 6)
        XCTAssertEqual(try XCTUnwrap(phase.last), -270, accuracy: 6)
        for (a, b) in zip(phase, phase.dropFirst()) { XCTAssertLessThan(abs(a - b), 30) }
    }

    /// Crossover at 1000 rad/s was past the end of a fixed sweep, which read as “never reaches 1”.
    func testSweepReachesAFastLoop() throws {
        let bode = try ControlSystems.bodeAnalysis(plant: ControlTransferFunction(numerator: [1], denominator: [1, 0]), loopGain: 1000)
        XCTAssertEqual(try XCTUnwrap(bode.margins.gainCrossover), 1000, accuracy: 15)
        XCTAssertEqual(try XCTUnwrap(bode.margins.phaseMarginDeg), 90, accuracy: 0.5)
        let filter = try ControlSystems.bodeAnalysis(plant: ControlTransferFunction(numerator: [10], denominator: [1e-12, 2e-6, 1]), loopGain: 1)
        XCTAssertNotNil(filter.margins.gainCrossover, "a 1 µs filter with gain 10 crosses 1 near 3 million rad/s")
    }

    /// Fixed time steps blow up when they are long beside the fastest pole. The loop itself is stable.
    func testAStableLoopStaysStableHoweverLongYouWatch() throws {
        let motor = try XCTUnwrap(ControlSystems.plant(id: .dcMotorSpeed)).transferFunction
        for seconds in [2.0, 20, 60, 100, 1000] {
            let run = try ControlSystems.stepTune(plant: motor, mode: .pi, gains: ControlPidGains(kp: 2, ki: 8), duration: seconds)
            XCTAssertTrue(run.stable, "\(seconds) s")
            XCTAssertEqual(try XCTUnwrap(run.closedLoop.last).y, 1, accuracy: 0.01)
        }
    }

    func testStepMatchesTheExactAnswer() throws {
        // 1/(s+1) → 1 − e^−t, and poles at −1 and −1000 → the slow pole decides.
        let lag = try ControlSystems.simulateStep(ControlTransferFunction(numerator: [1], denominator: [1, 1]), duration: 5, dt: 0.5)
        for s in lag { XCTAssertEqual(s.y, 1 - exp(-s.t), accuracy: 1e-9) }
        let stiff = try ControlSystems.simulateStep(ControlTransferFunction(numerator: [1000], denominator: [1, 1001, 1000]), duration: 5, dt: 0.5)
        for s in stiff where s.t > 0 { XCTAssertEqual(s.y, 1 - 1000 / 999 * exp(-s.t) + exp(-1000 * s.t) / 999, accuracy: 1e-6) }
    }

    /// P control settles away from 1. Overshoot and settling are measured from where it settles, as
    /// every textbook and stepinfo do; the distance from 1 is the steady-state error.
    func testOvershootIsMeasuredFromTheFinalValue() throws {
        // Kp = 1 on 4/(s² + 1.2s + 4): final value 0.5, ζ = 1.2 / (2√8) = 0.212, overshoot e^(−πζ/√(1−ζ²)) = 50.6 %.
        let plant = try XCTUnwrap(ControlSystems.plant(id: .secondOrder)).transferFunction
        let run = try ControlSystems.stepTune(plant: plant, mode: .p, gains: ControlPidGains(kp: 1), duration: 20)
        let metrics = try XCTUnwrap(run.metrics)
        XCTAssertEqual(metrics.overshoot, 50.6, accuracy: 0.6)
        XCTAssertEqual(metrics.steadyStateError, 0.5, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(metrics.settlingTime), 4 / 0.6, accuracy: 0.8)
    }

    func testRootsOfFactoredPolynomials() {
        let cases: [[Double]] = [
            [-0.1, -38.1966, -261.8034], [-1e-3, -1, -1000], [-2, -2, -2], [-1, -2, -3, -4, -5], [0, 0, -4], [-1e6, -1e6 / 3],
        ]
        for roots in cases {
            let polynomial = roots.reduce([1.0]) { ControlSystems.multiplyPolynomials($0, [1, -$1]) }
            let found = ControlSystems.polynomialRoots(polynomial)
            XCTAssertEqual(found.count, roots.count)
            for root in roots {
                let nearest = found.map { hypot($0.re - root, $0.im) }.min() ?? .infinity
                XCTAssertLessThan(nearest, max(1e-6, abs(root) * 1e-3), "\(root) in \(roots): \(found)")
            }
        }
    }

    /// “1, 1.2x, 4” used to become 1, 4: a different plant with no warning.
    func testAMistypedCoefficientIsAnErrorNotADifferentPlant() throws {
        for text in ["1, 1.2x, 4", "1, a", "1, 2..5"] {
            XCTAssertThrowsError(try ControlSystems.validateCustom(numeratorText: "1", denominatorText: text), text)
            XCTAssertThrowsError(try ControlSystems.validateCustom(numeratorText: text, denominatorText: "1, 2, 3, 4"), text)
        }
        // The minus sign the app itself prints is a minus sign.
        XCTAssertEqual(try ControlSystems.validateCustom(numeratorText: "1", denominatorText: "1, −1").denominator, [1, -1])
        XCTAssertEqual(try ControlSystems.validateCustom(numeratorText: "0, 0, 4", denominatorText: "1, 2").numerator, [4])
        XCTAssertThrowsError(try ControlSystems.validateCustom(numeratorText: "4, 1", denominatorText: "0, 1"), "improper once the leading zero is gone")
    }

    // MARK: Solenoid

    /// The gap sets the flux, so F = (N·I)² μ₀ A / (2g²). An iron core removes the rest of the path’s
    /// drop; it does not multiply the pull.
    func testPlungerForceIsNotMultipliedByTheCore() throws {
        let expected = pow(500.0 * 2, 2) * SolenoidDesign.mu0 * (.pi * 0.01 * 0.01) / (2 * 0.002 * 0.002)
        for mu in [1.0, 100, 1000] {
            let coil = try SolenoidDesign.design(lengthM: 0.05, meanRadiusM: 0.01, turns: 500, currentAmps: 2, wireAWG: 22,
                                                 relativePermeability: mu, airGapM: 0.002)
            XCTAssertEqual(try XCTUnwrap(coil.forceNewton), expected, accuracy: expected * 1e-9, "µᵣ \(mu)")
        }
    }

    /// 1000 A·t across 0.2 mm would be 6 T. Iron stops near 2 T, so the pull stops there too.
    func testPlungerForceWarnsPastSaturation() throws {
        let close = try SolenoidDesign.design(lengthM: 0.05, meanRadiusM: 0.01, turns: 500, currentAmps: 2, wireAWG: 22, airGapM: 0.0002)
        XCTAssertTrue(close.warnings.contains { $0.contains("gap") && $0.contains("saturat") }, "\(close.warnings)")
        let open = try SolenoidDesign.design(lengthM: 0.05, meanRadiusM: 0.01, turns: 500, currentAmps: 2, wireAWG: 22, airGapM: 0.002)
        XCTAssertFalse(open.warnings.contains { $0.contains("gap") && $0.contains("saturat") }, "\(open.warnings)")
    }
}
