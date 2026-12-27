import Foundation

// MARK: - Types
//
// Educational servo / process-control math ported from the website
// `controlEngine.ts`. Exact step between samples, Durand–Kerner roots, log Bode
// sweep — not for safety-critical commissioning.

private let controlEpsilon = 1e-9

public struct ControlComplex: Equatable, Sendable, Hashable {
    public var re: Double
    public var im: Double

    public init(re: Double, im: Double = 0) {
        self.re = re
        self.im = im
    }

    public var magnitude: Double { hypot(re, im) }
    public var phaseDeg: Double { atan2(im, re) * 180 / .pi }
}

public struct ControlTransferFunction: Equatable, Sendable {
    public var numerator: [Double]
    public var denominator: [Double]

    public init(numerator: [Double], denominator: [Double]) {
        self.numerator = numerator
        self.denominator = denominator
    }

    public var order: Int { max(0, denominator.count - 1) }
}

public struct ControlBodePoint: Equatable, Sendable {
    public var omega: Double
    public var magnitudeDb: Double
    public var phaseDeg: Double

    public init(omega: Double, magnitudeDb: Double, phaseDeg: Double) {
        self.omega = omega
        self.magnitudeDb = magnitudeDb
        self.phaseDeg = phaseDeg
    }
}

public struct ControlMargins: Equatable, Sendable {
    public var gainMarginDb: Double?
    public var phaseMarginDeg: Double?
    public var gainCrossover: Double?
    public var phaseCrossover: Double?

    public init(
        gainMarginDb: Double? = nil,
        phaseMarginDeg: Double? = nil,
        gainCrossover: Double? = nil,
        phaseCrossover: Double? = nil
    ) {
        self.gainMarginDb = gainMarginDb
        self.phaseMarginDeg = phaseMarginDeg
        self.gainCrossover = gainCrossover
        self.phaseCrossover = phaseCrossover
    }
}

public struct ControlStepSample: Equatable, Sendable {
    public var t: Double
    public var y: Double

    public init(t: Double, y: Double) {
        self.t = t
        self.y = y
    }
}

public struct ControlPerformance: Equatable, Sendable {
    public var riseTime: Double?
    public var peakTime: Double?
    public var overshoot: Double
    public var settlingTime: Double?
    public var steadyStateError: Double
    public var finalValue: Double

    public init(
        riseTime: Double?,
        peakTime: Double?,
        overshoot: Double,
        settlingTime: Double?,
        steadyStateError: Double,
        finalValue: Double
    ) {
        self.riseTime = riseTime
        self.peakTime = peakTime
        self.overshoot = overshoot
        self.settlingTime = settlingTime
        self.steadyStateError = steadyStateError
        self.finalValue = finalValue
    }
}

public struct ControlPidGains: Equatable, Sendable {
    public var kp: Double
    public var ki: Double
    public var kd: Double

    public init(kp: Double, ki: Double = 0, kd: Double = 0) {
        self.kp = kp
        self.ki = ki
        self.kd = kd
    }
}

public enum ControlControllerMode: String, CaseIterable, Sendable, Hashable {
    case open
    case p
    case pi
    case pid

    public var displayName: String {
        switch self {
        case .open: return "Open loop"
        case .p: return "P"
        case .pi: return "PI"
        case .pid: return "PID"
        }
    }
}

public enum ControlPlantID: String, CaseIterable, Sendable, Hashable, Codable {
    case firstOrder = "first-order"
    case secondOrder = "second-order"
    case integrator = "integrator"
    case dcMotorSpeed = "dc-motor-speed"
    case motorPosition = "motor-position"
    case thermal = "thermal"
    case unstableFirstOrder = "unstable-first-order"
    case custom = "custom"

    public var displayName: String {
        switch self {
        case .firstOrder: return "First-order lag"
        case .secondOrder: return "Second-order, lightly damped"
        case .integrator: return "Integrator"
        case .dcMotorSpeed: return "DC motor speed"
        case .motorPosition: return "Motor position"
        case .thermal: return "Thermal process"
        case .unstableFirstOrder: return "Unstable first-order"
        case .custom: return "Custom G(s)"
        }
    }
}

public struct ControlPlant: Equatable, Sendable, Identifiable {
    public var id: ControlPlantID
    public var name: String
    public var summary: String
    public var teaches: String
    public var display: String
    public var transferFunction: ControlTransferFunction
    public var suggested: ControlPidGains
    public var duration: Double

    public var idValue: ControlPlantID { id }
}

public struct ControlPlantSummary: Equatable, Sendable {
    public var plantID: ControlPlantID
    public var name: String
    public var display: String
    public var summary: String
    public var teaches: String
    public var order: Int
    public var dcGain: Double
    public var openLoopStable: Bool
    public var poles: [ControlComplex]
    public var zeros: [ControlComplex]
    public var transferFunction: ControlTransferFunction
    public var duration: Double
    public var suggested: ControlPidGains

    public init(
        plantID: ControlPlantID,
        name: String,
        display: String,
        summary: String,
        teaches: String,
        order: Int,
        dcGain: Double,
        openLoopStable: Bool,
        poles: [ControlComplex],
        zeros: [ControlComplex],
        transferFunction: ControlTransferFunction,
        duration: Double,
        suggested: ControlPidGains
    ) {
        self.plantID = plantID
        self.name = name
        self.display = display
        self.summary = summary
        self.teaches = teaches
        self.order = order
        self.dcGain = dcGain
        self.openLoopStable = openLoopStable
        self.poles = poles
        self.zeros = zeros
        self.transferFunction = transferFunction
        self.duration = duration
        self.suggested = suggested
    }
}

public struct ControlStepResult: Equatable, Sendable {
    public var mode: ControlControllerMode
    public var gains: ControlPidGains
    public var stable: Bool
    public var diverged: Bool
    public var metrics: ControlPerformance?
    public var closedLoop: [PlotPoint]
    public var openLoop: [PlotPoint]
    public var closedLoopTF: ControlTransferFunction
    public var formula: String

    public init(
        mode: ControlControllerMode,
        gains: ControlPidGains,
        stable: Bool,
        diverged: Bool,
        metrics: ControlPerformance?,
        closedLoop: [PlotPoint],
        openLoop: [PlotPoint],
        closedLoopTF: ControlTransferFunction,
        formula: String,
        comparison: [ControlCompareTrace] = []
    ) {
        self.mode = mode
        self.gains = gains
        self.stable = stable
        self.diverged = diverged
        self.metrics = metrics
        self.closedLoop = closedLoop
        self.openLoop = openLoop
        self.closedLoopTF = closedLoopTF
        self.formula = formula
        self.comparison = comparison
    }

    /// Open / P / PI / PID overlays when the operator asks to compare responses.
    public var comparison: [ControlCompareTrace]
}

public struct ControlCompareTrace: Equatable, Sendable {
    public var mode: ControlControllerMode
    public var gains: ControlPidGains
    public var stable: Bool
    public var metrics: ControlPerformance?
    public var samples: [PlotPoint]

    public init(
        mode: ControlControllerMode,
        gains: ControlPidGains,
        stable: Bool,
        metrics: ControlPerformance?,
        samples: [PlotPoint]
    ) {
        self.mode = mode
        self.gains = gains
        self.stable = stable
        self.metrics = metrics
        self.samples = samples
    }
}

/// Ziegler–Nichols form. Raw values match the website `ZnForm`.
public enum ControlZnForm: String, CaseIterable, Sendable, Hashable {
    case p = "P"
    case pi = "PI"
    case pid = "PID"

    public var displayName: String { rawValue }

    public var controllerMode: ControlControllerMode {
        switch self {
        case .p: return .p
        case .pi: return .pi
        case .pid: return .pid
        }
    }

    public static func from(mode: ControlControllerMode) -> ControlZnForm {
        switch mode {
        case .open, .pid: return .pid
        case .p: return .p
        case .pi: return .pi
        }
    }
}

/// Classic 1942 table vs the common reduced-overshoot (“modified”) table.
public enum ControlZnVariant: String, CaseIterable, Sendable, Hashable {
    case classic
    case modified

    public var displayName: String {
        switch self {
        case .classic: return "Classic"
        case .modified: return "Modified"
        }
    }
}

public struct ControlZnGains: Equatable, Sendable {
    public var kp: Double
    public var ki: Double
    public var kd: Double
    public var ti: Double
    public var td: Double

    public init(kp: Double, ki: Double, kd: Double, ti: Double, td: Double) {
        self.kp = kp
        self.ki = ki
        self.kd = kd
        self.ti = ti
        self.td = td
    }

    public var pid: ControlPidGains { ControlPidGains(kp: kp, ki: ki, kd: kd) }
}

public struct ControlUltimateGain: Equatable, Sendable {
    public var ku: Double?
    public var pu: Double?
    public var omega: Double?

    public init(ku: Double?, pu: Double?, omega: Double?) {
        self.ku = ku
        self.pu = pu
        self.omega = omega
    }
}

public struct ControlFopdtFit: Equatable, Sendable {
    public var k: Double
    public var l: Double
    public var t: Double

    public init(k: Double, l: Double, t: Double) {
        self.k = k
        self.l = l
        self.t = t
    }
}

public struct ControlBodeResult: Equatable, Sendable {
    public var magnitude: [PlotPoint]
    public var phase: [PlotPoint]
    public var closedMagnitude: [PlotPoint]
    public var margins: ControlMargins
    public var bandwidth: Double?
    public var closedLoopStable: Bool
    public var relativeStability: String
    public var formula: String

    /// A stable loop whose phase never reaches −180° can take any gain.
    public var gainMarginText: String {
        if margins.gainMarginDb == nil, closedLoopStable { return "∞" }
        return ControlSystems.formatFinite(margins.gainMarginDb, digits: 1, suffix: " dB")
    }

    public init(
        magnitude: [PlotPoint],
        phase: [PlotPoint],
        closedMagnitude: [PlotPoint],
        margins: ControlMargins,
        bandwidth: Double?,
        closedLoopStable: Bool,
        relativeStability: String,
        formula: String
    ) {
        self.magnitude = magnitude
        self.phase = phase
        self.closedMagnitude = closedMagnitude
        self.margins = margins
        self.bandwidth = bandwidth
        self.closedLoopStable = closedLoopStable
        self.relativeStability = relativeStability
        self.formula = formula
    }
}

public struct ControlLeadParts: Equatable, Sendable {
    public var r1: Double
    public var c1: Double
    public var r2: Double
    public var c2: Double
    public var dcGain: Double

    public init(r1: Double, c1: Double, r2: Double, c2: Double, dcGain: Double) {
        self.r1 = r1
        self.c1 = c1
        self.r2 = r2
        self.c2 = c2
        self.dcGain = dcGain
    }
}

public struct ControlLeadResult: Equatable, Sendable {
    public var alpha: Double
    public var timeConstant: Double
    public var compensator: ControlTransferFunction
    public var display: String
    public var parts: ControlLeadParts
    public var plantStep: [PlotPoint]
    public var leadStep: [PlotPoint]
    public var plantMetrics: ControlPerformance
    public var leadMetrics: ControlPerformance
    public var formula: String

    public init(
        alpha: Double,
        timeConstant: Double,
        compensator: ControlTransferFunction,
        display: String,
        parts: ControlLeadParts,
        plantStep: [PlotPoint],
        leadStep: [PlotPoint],
        plantMetrics: ControlPerformance,
        leadMetrics: ControlPerformance,
        formula: String
    ) {
        self.alpha = alpha
        self.timeConstant = timeConstant
        self.compensator = compensator
        self.display = display
        self.parts = parts
        self.plantStep = plantStep
        self.leadStep = leadStep
        self.plantMetrics = plantMetrics
        self.leadMetrics = leadMetrics
        self.formula = formula
    }
}

// MARK: - Plant library

public enum ControlSystems {
    public static let defaultPlantID: ControlPlantID = .secondOrder

    public static let libraryPlants: [ControlPlant] = [
        ControlPlant(
            id: .firstOrder,
            name: "First-order lag",
            summary: "An RC filter, a tank level, a room warming up — one storage element, no oscillation.",
            teaches: "Proportional gain alone leaves a permanent offset. Add integral action and the error goes to zero.",
            display: "1 / (2s + 1)",
            transferFunction: ControlTransferFunction(numerator: [1], denominator: [2, 1]),
            suggested: ControlPidGains(kp: 2, ki: 1, kd: 0),
            duration: 15
        ),
        ControlPlant(
            id: .secondOrder,
            name: "Second-order, lightly damped",
            summary: "ζ = 0.3, ωₙ = 2 rad/s. The underdamped ringing response.",
            teaches: "Derivative action damps the ringing. Push Kp up without Kd and the overshoot grows fast.",
            display: "4 / (s² + 1.2s + 4)",
            transferFunction: ControlTransferFunction(numerator: [4], denominator: [1, 1.2, 4]),
            suggested: ControlPidGains(kp: 1, ki: 0.5, kd: 0.4),
            duration: 20
        ),
        ControlPlant(
            id: .integrator,
            name: "Integrator",
            summary: "Velocity in, position out. The output never settles on its own.",
            teaches: "The plant already integrates, so proportional control alone tracks a step with no offset — adding Ki here mostly buys overshoot.",
            display: "1 / s",
            transferFunction: ControlTransferFunction(numerator: [1], denominator: [1, 0]),
            suggested: ControlPidGains(kp: 1, ki: 0, kd: 0),
            duration: 12
        ),
        ControlPlant(
            id: .dcMotorSpeed,
            name: "DC motor speed",
            summary: "Armature dynamics with inertia, damping, and back-EMF. Fast electrical pole, slow mechanical one.",
            teaches: "A stiff plant: the two poles are decades apart, so the loop reacts far faster than the mechanical settling suggests.",
            display: "0.6 / (0.002s² + 0.08s + 0.52)",
            transferFunction: ControlTransferFunction(numerator: [0.6], denominator: [0.002, 0.08, 0.52]),
            suggested: ControlPidGains(kp: 2, ki: 8, kd: 0),
            duration: 2
        ),
        ControlPlant(
            id: .motorPosition,
            name: "Motor position",
            summary: "The same motor driving a position axis — a lag in series with an integrator.",
            teaches: "Classic servo shape. Integral action is rarely needed and usually costs you phase margin.",
            display: "1 / (0.5s² + s)",
            transferFunction: ControlTransferFunction(numerator: [1], denominator: [0.5, 1, 0]),
            suggested: ControlPidGains(kp: 2, ki: 0, kd: 1),
            duration: 12
        ),
        ControlPlant(
            id: .thermal,
            name: "Thermal process",
            summary: "Two cascaded thermal masses, heavily overdamped — an oven or heat exchanger.",
            teaches: "Slow and forgiving. PI is almost always enough; derivative action mostly amplifies sensor noise here.",
            display: "1 / (20s² + 12s + 1)",
            transferFunction: ControlTransferFunction(numerator: [1], denominator: [20, 12, 1]),
            suggested: ControlPidGains(kp: 3, ki: 0.4, kd: 0),
            duration: 90
        ),
        ControlPlant(
            id: .unstableFirstOrder,
            name: "Unstable first-order",
            summary: "A pole in the right half plane — it runs away unless feedback holds it.",
            teaches: "Open loop diverges. Feedback is not an improvement here, it is the only thing making the system usable.",
            display: "1 / (s − 1)",
            transferFunction: ControlTransferFunction(numerator: [1], denominator: [1, -1]),
            suggested: ControlPidGains(kp: 4, ki: 2, kd: 0),
            duration: 12
        ),
    ]

    public static func plant(id: ControlPlantID) -> ControlPlant? {
        libraryPlants.first { $0.id == id }
    }

    /// Highest-power-first coefficients, comma or space separated. Skips what it cannot read; use
    /// `readPolynomial` for typed input, where a skipped term would be a different plant.
    public static func parsePolynomial(_ input: String) -> [Double] {
        coefficientWords(input).compactMap(Double.init)
    }

    /// Typed coefficients. Anything unreadable is an error that names it.
    public static func readPolynomial(_ input: String, name: String) throws -> [Double] {
        try coefficientWords(input).map { word in
            guard let value = Double(word), value.isFinite else {
                throw CalcError.outOfRange("“\(word)” in the \(name) is not a number.")
            }
            return value
        }
    }

    private static func coefficientWords(_ input: String) -> [String] {
        input.replacingOccurrences(of: "−", with: "-")
            .split(whereSeparator: { $0 == "," || $0 == ";" || $0.isWhitespace })
            .map(String.init)
    }

    public static func validateCustom(
        numeratorText: String,
        denominatorText: String
    ) throws -> ControlTransferFunction {
        // Leading zeros are not a higher order.
        let numerator = Array(try readPolynomial(numeratorText, name: "numerator").drop { $0 == 0 })
        let typedDenominator = try readPolynomial(denominatorText, name: "denominator")
        let denominator = Array(typedDenominator.drop { $0 == 0 })
        guard !numerator.isEmpty else {
            throw CalcError.missing("numerator coefficients (highest power first)")
        }
        guard !typedDenominator.isEmpty else {
            throw CalcError.missing("denominator coefficients (highest power first)")
        }
        guard !denominator.isEmpty else {
            throw CalcError.outOfRange("Denominator cannot be all zeros.")
        }
        guard numerator.count <= denominator.count else {
            throw CalcError.outOfRange("Improper TF (num degree > den degree). Add poles or reduce the numerator order.")
        }
        return ControlTransferFunction(numerator: numerator, denominator: denominator)
    }

    public static func resolvePlant(
        id: ControlPlantID,
        numeratorText: String = "",
        denominatorText: String = ""
    ) throws -> ControlPlantSummary {
        let library: ControlPlant
        let tf: ControlTransferFunction
        let name: String
        let display: String
        let summary: String
        let teaches: String
        let duration: Double
        let suggested: ControlPidGains

        if id == .custom {
            tf = try validateCustom(numeratorText: numeratorText, denominatorText: denominatorText)
            library = libraryPlants[1]
            name = "Custom transfer function"
            display = formatTransferFunction(tf)
            summary = "Your coefficients feed every analysis section in this lab."
            teaches = "Highest power first. Example: num 4 and den 1, 1.2, 4 is 4 / (s² + 1.2s + 4)."
            duration = suggestedDuration(for: tf)
            suggested = ControlPidGains(kp: 1, ki: 0.4, kd: 0.2)
        } else if let plant = plant(id: id) {
            library = plant
            tf = plant.transferFunction
            name = plant.name
            display = plant.display
            summary = plant.summary
            teaches = plant.teaches
            duration = plant.duration
            suggested = plant.suggested
        } else {
            throw CalcError.notListed("Unknown plant.")
        }

        let map = poleZeroMap(tf)
        return ControlPlantSummary(
            plantID: id == .custom ? .custom : library.id,
            name: name,
            display: display,
            summary: summary,
            teaches: teaches,
            order: tf.order,
            dcGain: dcGain(tf),
            openLoopStable: isStable(tf),
            poles: map.poles,
            zeros: map.zeros,
            transferFunction: tf,
            duration: duration,
            suggested: suggested
        )
    }

    public static func firstOrderPlant(km: Double, tau: Double) -> ControlTransferFunction {
        ControlTransferFunction(numerator: [km], denominator: [tau, 1])
    }

    public static func secondOrderPlant(wn: Double, zeta: Double, gain: Double = 1) -> ControlTransferFunction {
        let wn2 = wn * wn
        return ControlTransferFunction(numerator: [gain * wn2], denominator: [1, 2 * zeta * wn, wn2])
    }

    // MARK: Polynomials

    public static func normalizePolynomial(_ coefficients: [Double]) -> [Double] {
        let trimmed = droppingLeadingZeros(coefficients)
        guard let lead = trimmed.first, lead != 0 else { return [0] }
        return trimmed.map { $0 / lead }
    }

    /// Drops leading terms that are zero, or only rounding dust beside the others. A real small one,
    /// such as 1e-12 s² in a microsecond filter, stays.
    private static func droppingLeadingZeros(_ coefficients: [Double]) -> [Double] {
        let dust = (coefficients.map(abs).max() ?? 0) * 1e-15
        var trimmed = coefficients[...]
        while trimmed.count > 1, abs(trimmed[trimmed.startIndex]) <= dust { trimmed.removeFirst() }
        return Array(trimmed)
    }

    public static func padPolynomial(_ coefficients: [Double], size: Int) -> [Double] {
        if coefficients.count >= size { return Array(coefficients) }
        return Array(repeating: 0, count: size - coefficients.count) + coefficients
    }

    public static func addPolynomials(_ a: [Double], _ b: [Double]) -> [Double] {
        let size = max(a.count, b.count)
        let left = padPolynomial(a, size: size)
        let right = padPolynomial(b, size: size)
        return zip(left, right).map { $0 + $1 }
    }

    public static func multiplyPolynomials(_ a: [Double], _ b: [Double]) -> [Double] {
        guard !a.isEmpty, !b.isEmpty else { return [0] }
        var out = Array(repeating: 0.0, count: a.count + b.count - 1)
        for i in 0..<a.count {
            for j in 0..<b.count {
                out[i + j] += a[i] * b[j]
            }
        }
        return out
    }

    // MARK: Complex / evaluation

    public static func evaluatePolynomial(_ coefficients: [Double], at s: ControlComplex) -> ControlComplex {
        coefficients.reduce(ControlComplex(re: 0, im: 0)) { acc, coeff in
            complexAdd(complexMul(acc, s), ControlComplex(re: coeff))
        }
    }

    public static func evaluateTransferFunction(_ tf: ControlTransferFunction, omega: Double) -> ControlComplex {
        let s = ControlComplex(re: 0, im: omega)
        return complexDiv(evaluatePolynomial(tf.numerator, at: s), evaluatePolynomial(tf.denominator, at: s))
    }

    public static func bodeResponse(
        _ tf: ControlTransferFunction,
        minOmega: Double = 0.1,
        maxOmega: Double = 100,
        points: Int = 140
    ) -> [ControlBodePoint] {
        let count = max(points, 2)
        let ratio = maxOmega / max(minOmega, controlEpsilon)
        let map = poleZeroMap(tf)
        return (0..<count).map { index in
            let fraction = Double(index) / Double(count - 1)
            let omega = minOmega * pow(ratio, fraction)
            let response = evaluateTransferFunction(tf, omega: omega)
            return ControlBodePoint(
                omega: omega,
                magnitudeDb: 20 * log10(max(response.magnitude, controlEpsilon)),
                phaseDeg: continuousPhaseDeg(tf, poles: map.poles, zeros: map.zeros, omega: omega)
            )
        }
    }

    /// Phase added up from each pole and zero, so it runs smoothly past −180° where atan2 jumps to +180°.
    private static func continuousPhaseDeg(
        _ tf: ControlTransferFunction,
        poles: [ControlComplex],
        zeros: [ControlComplex],
        omega: Double
    ) -> Double {
        func angle(_ root: ControlComplex) -> Double {
            // Rounding can put a pole that belongs on the axis just to its right.
            let onAxis = abs(root.re) <= 1e-7 * root.magnitude
            if root.re <= 0 || onAxis {
                return atan2(omega - root.im, onAxis ? 0 : -root.re)
            }
            let turn = root.im < 0 ? -Double.pi : .pi
            return turn - atan2(omega - root.im, root.re)
        }
        let gain = (droppingLeadingZeros(tf.numerator).first ?? 0) * (droppingLeadingZeros(tf.denominator).first ?? 1)
        let sum = zeros.map(angle).reduce(0, +) - poles.map(angle).reduce(0, +) - (gain < 0 ? .pi : 0)
        return sum * 180 / .pi
    }

    /// A sweep wide enough to hold every pole and zero, and both ends of |G| = 1 where it has them.
    static func sweepRange(_ openLoop: ControlTransferFunction) -> (min: Double, max: Double) {
        let map = poleZeroMap(openLoop)
        let corners = (map.poles + map.zeros).map(\.magnitude).filter { $0 > 0 && $0.isFinite }
        var low = min(0.05, (corners.min() ?? 0.5) / 10)
        var high = max(200, (corners.max() ?? 20) * 10)
        func gain(_ omega: Double) -> Double { evaluateTransferFunction(openLoop, omega: omega).magnitude }
        if map.poles.count > map.zeros.count { while gain(high) > 0.5, high < 1e15 { high *= 10 } }
        if map.poles.contains(where: { $0.magnitude == 0 }) { while gain(low) < 2, gain(low) > 0, low > 1e-12 { low /= 10 } }
        return (low, high)
    }

    private static func pointCount(_ range: (min: Double, max: Double), perDecade: Double) -> Int {
        max(120, Int((log10(range.max / range.min) * perDecade).rounded(.up)))
    }

    /// The crossing nearest to trouble when there are several.
    public static func computeMargins(_ points: [ControlBodePoint]) -> ControlMargins {
        var margins = ControlMargins()
        guard points.count >= 2 else { return margins }
        /// Where a value passes zero between two points, on the log-frequency axis. Resting on zero is not a crossing.
        func crossing(_ a: Double, _ b: Double) -> Double? {
            let tolerance = 1e-6
            guard (a < -tolerance && b > -tolerance) || (a > tolerance && b < tolerance) else { return nil }
            return a / (a - b)
        }
        for (prev, next) in zip(points, points.dropFirst()) {
            func omega(_ part: Double) -> Double { prev.omega * pow(next.omega / prev.omega, part) }
            if let part = crossing(prev.magnitudeDb, next.magnitudeDb) {
                var margin = 180 + prev.phaseDeg + (next.phaseDeg - prev.phaseDeg) * part
                while margin > 180 { margin -= 360 }
                if abs(margin) < abs(margins.phaseMarginDeg ?? .infinity) {
                    margins.phaseMarginDeg = margin
                    margins.gainCrossover = omega(part)
                }
            }
            for line in [180.0, -180, -540] {
                guard let part = crossing(prev.phaseDeg - line, next.phaseDeg - line) else { continue }
                let margin = -(prev.magnitudeDb + (next.magnitudeDb - prev.magnitudeDb) * part)
                if abs(margin) < abs(margins.gainMarginDb ?? .infinity) {
                    margins.gainMarginDb = margin
                    margins.phaseCrossover = omega(part)
                }
            }
        }
        return margins
    }

    public static func closedLoopBandwidth(
        _ openLoop: ControlTransferFunction,
        minOmega: Double = 0.01,
        maxOmega: Double = 500,
        points: Int = 240
    ) -> Double? {
        let closed = closedLoopTransferFunction(openLoop)
        let dc = dcGain(closed)
        guard dc.isFinite, abs(dc) >= controlEpsilon else { return nil }
        let thresholdDb = 20 * log10(max(abs(dc), controlEpsilon)) - 3
        let bode = bodeResponse(closed, minOmega: minOmega, maxOmega: maxOmega, points: points)
        for index in 1..<bode.count {
            let prev = bode[index - 1]
            let next = bode[index]
            if prev.magnitudeDb >= thresholdDb && next.magnitudeDb <= thresholdDb {
                let ratio = (thresholdDb - prev.magnitudeDb) / ((next.magnitudeDb - prev.magnitudeDb) == 0 ? 1 : (next.magnitudeDb - prev.magnitudeDb))
                return prev.omega * pow(next.omega / prev.omega, ratio)
            }
        }
        return nil
    }

    public static func dcGain(_ tf: ControlTransferFunction) -> Double {
        let num = tf.numerator.last ?? 0
        let den = tf.denominator.last ?? 0
        if den == 0 { return .infinity }
        return num / den
    }

    public static func isStable(_ tf: ControlTransferFunction) -> Bool {
        polynomialRoots(tf.denominator).allSatisfy { $0.re < -controlEpsilon }
    }

    public static func poleZeroMap(_ tf: ControlTransferFunction) -> (poles: [ControlComplex], zeros: [ControlComplex]) {
        (polynomialRoots(tf.denominator), polynomialRoots(tf.numerator))
    }

    public static func polynomialRoots(_ coefficients: [Double]) -> [ControlComplex] {
        var p = normalizePolynomial(coefficients)
        guard p != [0] else { return [] }
        // Roots at the origin are exact.
        var roots: [ControlComplex] = []
        while p.count > 1, p.last == 0 { p.removeLast(); roots.append(ControlComplex(re: 0)) }
        let order = p.count - 1
        if order <= 0 { return roots }
        if order == 1 { return roots + [ControlComplex(re: -p[1])] }
        if order == 2 {
            let half = p[1] / 2
            let inside = half * half - p[2]
            if inside < 0 {
                let im = (-inside).squareRoot()
                return roots + [ControlComplex(re: -half, im: im), ControlComplex(re: -half, im: -im)]
            }
            // The far root first; the near one from the product, so it is not lost to rounding.
            let far = -(half + (half < 0 ? -1 : 1) * inside.squareRoot())
            return roots + [ControlComplex(re: far), ControlComplex(re: p[2] / far)]
        }
        // Durand–Kerner on roots scaled to about 1. The starting guesses are not symmetric about the
        // real axis: guesses that are can stay stuck there.
        let size = pow(abs(p[order]), 1 / Double(order))
        let scaled = p.enumerated().map { $0.element / pow(size, Double($0.offset)) }
        let seed = ControlComplex(re: 0.4, im: 0.9)
        var found: [ControlComplex] = [ControlComplex(re: 1)]
        while found.count < order { found.append(complexMul(found[found.count - 1], seed)) }
        for _ in 0..<1000 {
            var worst = 0.0
            for index in found.indices {
                var divisor = ControlComplex(re: 1)
                for other in found.indices where other != index {
                    divisor = complexMul(divisor, complexSub(found[index], found[other]))
                }
                guard divisor.magnitude > 0 else { continue }
                let step = complexDiv(evaluatePolynomial(scaled, at: found[index]), divisor)
                guard step.re.isFinite, step.im.isFinite else { continue }
                found[index] = complexSub(found[index], step)
                worst = max(worst, step.magnitude / max(found[index].magnitude, 1e-30))
            }
            if worst < 1e-14 { break }
        }
        return roots + found.map { root in
            let real = abs(root.im) <= 1e-9 * root.magnitude
            return ControlComplex(re: root.re * size, im: real ? 0 : root.im * size)
        }
    }

    public static func pidTransferFunction(_ gains: ControlPidGains) -> ControlTransferFunction {
        if abs(gains.ki) < controlEpsilon {
            if abs(gains.kd) < controlEpsilon {
                return ControlTransferFunction(numerator: [gains.kp], denominator: [1])
            }
            return ControlTransferFunction(numerator: [gains.kd, gains.kp], denominator: [1])
        }
        return ControlTransferFunction(numerator: [gains.kd, gains.kp, gains.ki], denominator: [1, 0])
    }

    public static func seriesTransferFunction(
        _ a: ControlTransferFunction,
        _ b: ControlTransferFunction
    ) -> ControlTransferFunction {
        ControlTransferFunction(
            numerator: multiplyPolynomials(a.numerator, b.numerator),
            denominator: multiplyPolynomials(a.denominator, b.denominator)
        )
    }

    public static func closedLoopTransferFunction(_ openLoop: ControlTransferFunction) -> ControlTransferFunction {
        ControlTransferFunction(
            numerator: openLoop.numerator,
            denominator: addPolynomials(openLoop.denominator, openLoop.numerator)
        )
    }

    public static func gainsForMode(_ mode: ControlControllerMode, _ gains: ControlPidGains) -> ControlPidGains {
        switch mode {
        case .open: return ControlPidGains(kp: 0, ki: 0, kd: 0)
        case .p: return ControlPidGains(kp: gains.kp, ki: 0, kd: 0)
        case .pi: return ControlPidGains(kp: gains.kp, ki: gains.ki, kd: 0)
        case .pid: return gains
        }
    }

    /// Ziegler–Nichols from ultimate gain Ku and ultimate period Pu.
    /// Same table as website `zieglerNicholsUltimate` (classic 1942 vs modified).
    public static func zieglerNicholsUltimate(
        ku: Double,
        pu: Double,
        form: ControlZnForm = .pid,
        variant: ControlZnVariant = .classic
    ) throws -> ControlZnGains {
        guard ku.isFinite, ku > 0 else { throw CalcError.nonPositive("Ku") }
        guard pu.isFinite, pu > 0 else { throw CalcError.nonPositive("Pu") }
        var kp = 0.0
        var ti = Double.infinity
        var td = 0.0
        if variant == .classic {
            switch form {
            case .p:
                kp = 0.5 * ku
            case .pi:
                kp = 0.45 * ku
                ti = pu / 1.2
            case .pid:
                kp = 0.6 * ku
                ti = pu / 2
                td = pu / 8
            }
        } else {
            switch form {
            case .p:
                kp = 0.2 * ku
            case .pi:
                kp = 0.28 * ku
                ti = pu / 2
            case .pid:
                kp = 0.33 * ku
                ti = pu / 2
                td = pu / 3
            }
        }
        return ControlZnGains(
            kp: kp,
            ki: ti.isFinite ? kp / ti : 0,
            kd: kp * td,
            ti: ti,
            td: td
        )
    }

    /// Open-loop Ziegler–Nichols from FOPDT K, L, T.
    /// Same table as website `zieglerNicholsReactionCurve`.
    public static func zieglerNicholsReactionCurve(
        k: Double,
        l: Double,
        t: Double,
        form: ControlZnForm = .pid,
        variant: ControlZnVariant = .classic
    ) throws -> ControlZnGains {
        guard k.isFinite, k > 0 else { throw CalcError.nonPositive("FOPDT K") }
        guard l.isFinite, l > 0 else { throw CalcError.nonPositive("FOPDT L") }
        guard t.isFinite, t > 0 else { throw CalcError.nonPositive("FOPDT T") }
        let kl = k * l
        var kp = 0.0
        var ti = Double.infinity
        var td = 0.0
        if variant == .classic {
            switch form {
            case .p:
                kp = t / kl
            case .pi:
                kp = (0.9 * t) / kl
                ti = l / 0.3
            case .pid:
                kp = (1.2 * t) / kl
                ti = 2 * l
                td = 0.5 * l
            }
        } else {
            switch form {
            case .p:
                kp = (0.5 * t) / kl
            case .pi:
                kp = (0.6 * t) / kl
                ti = 4 * l
            case .pid:
                kp = (0.95 * t) / kl
                ti = 2.4 * l
                td = 0.42 * l
            }
        }
        return ControlZnGains(
            kp: kp,
            ki: ti.isFinite ? kp / ti : 0,
            kd: kp * td,
            ti: ti,
            td: td
        )
    }

    /// Fit FOPDT K, L, T from a unit-step using the 28%/63% points (no tangent).
    public static func fitReactionCurve(_ samples: [ControlStepSample]) -> ControlFopdtFit {
        let y0 = samples.first?.y ?? 0
        let yf = samples.last?.y ?? y0
        let k = yf - y0
        func at(_ frac: Double) -> Double? {
            let target = y0 + frac * k
            return samples.first { sample in
                k >= 0 ? sample.y >= target : sample.y <= target
            }?.t
        }
        guard let t28 = at(0.28), let t63 = at(0.63), t63 > t28 else {
            return ControlFopdtFit(k: k, l: .nan, t: .nan)
        }
        let t = (t63 - t28) / 0.67
        let l = max(0, t63 - t)
        return ControlFopdtFit(k: k, l: l, t: t)
    }

    /// Smallest K > 0 at which a closed-loop pole reaches the imaginary axis.
    /// Ku and Pu = 2π / ωu when a crossing exists. Website `ultimateGain`.
    public static func ultimateGain(_ tf: ControlTransferFunction, kMax: Double = 400) -> ControlUltimateGain {
        func probe(_ gain: Double) -> [ControlComplex] {
            polynomialRoots(closedLoopFromGain(tf, gain: gain).denominator)
        }
        func realMax(_ gain: Double) -> Double {
            probe(gain).map(\.re).max() ?? -.infinity
        }
        if realMax(1e-6) >= 0, realMax(kMax) >= 0 {
            let imag = probe(1e-6).first { abs($0.re) < 0.05 }
            let omega = imag.map { abs($0.im) } ?? 0
            return ControlUltimateGain(
                ku: 0,
                pu: imag != nil && omega > controlEpsilon ? (2 * .pi) / omega : nil,
                omega: imag != nil && omega > controlEpsilon ? omega : nil
            )
        }
        var lo = 1e-6
        var hi = kMax
        if realMax(hi) < 0 {
            return ControlUltimateGain(ku: nil, pu: nil, omega: nil)
        }
        for _ in 0..<42 {
            let mid = (lo + hi) / 2
            if realMax(mid) >= 0 { hi = mid } else { lo = mid }
        }
        let poles = probe(hi)
        guard let first = poles.first else {
            return ControlUltimateGain(ku: hi, pu: nil, omega: nil)
        }
        let imag = poles.reduce(first) { best, pole in
            abs(pole.re) < abs(best.re) ? pole : best
        }
        let omega = abs(imag.im)
        return ControlUltimateGain(
            ku: hi,
            pu: omega > controlEpsilon ? (2 * .pi) / omega : nil,
            omega: omega > controlEpsilon ? omega : nil
        )
    }

    private static func closedLoopFromGain(_ tf: ControlTransferFunction, gain: Double) -> ControlTransferFunction {
        closedLoopTransferFunction(
            seriesTransferFunction(
                ControlTransferFunction(numerator: [gain], denominator: [1]),
                tf
            )
        )
    }

    public static func leadCompensator(alpha: Double, timeConstant: Double, gain: Double = 1) -> ControlTransferFunction {
        ControlTransferFunction(
            numerator: [gain * timeConstant, gain],
            denominator: [alpha * timeConstant, 1]
        )
    }

    /// Phase-lead placement: α = (1−sin φ)/(1+sin φ), T = 1 / (ωm √α).
    public static func designLeadPhaseBump(phaseDeg: Double, omega: Double) throws -> (alpha: Double, timeConstant: Double, tf: ControlTransferFunction) {
        guard phaseDeg.isFinite else { throw CalcError.missing("a phase bump") }
        guard omega.isFinite, omega > 0 else { throw CalcError.nonPositive("ωm") }
        guard phaseDeg > 0, phaseDeg < 80 else {
            throw CalcError.outOfRange("Phase bump must be between 0° and 80°.")
        }
        let phi = phaseDeg * .pi / 180
        let s = sin(phi)
        let alpha = (1 - s) / (1 + s)
        let timeConstant = 1 / (omega * sqrt(alpha))
        return (alpha, timeConstant, leadCompensator(alpha: alpha, timeConstant: timeConstant))
    }

    public static func leadNetworkParts(alpha: Double, timeConstant: Double, c1: Double = 1e-7) -> ControlLeadParts {
        let c2 = c1
        let r1 = timeConstant / c1
        let r2 = (alpha * timeConstant) / c2
        return ControlLeadParts(r1: r1, c1: c1, r2: r2, c2: c2, dcGain: -r2 / r1)
    }

    public static func formatComplex(_ value: ControlComplex) -> String {
        let real = String(format: "%.3f", value.re)
        let imag = String(format: "%.3f", abs(value.im))
        let sign = value.im >= 0 ? "+" : "−"
        return "\(real) \(sign) \(imag)j"
    }

    public static func formatPolynomial(_ coefficients: [Double]) -> String {
        var terms: [String] = []
        let last = coefficients.count - 1
        for (index, value) in coefficients.enumerated() {
            if value == 0 { continue }
            let power = last - index
            let absv = abs(value)
            let coeff: String
            if power != 0, abs(absv - 1) < 1e-9 {
                coeff = value < 0 ? "−" : ""
            } else if absv == absv.rounded(), abs(absv - absv.rounded()) < 1e-9 {
                coeff = "\(value < 0 ? "−" : "")\(SafeInt.wholeText(absv))"
            } else {
                var text = String(format: "%.4g", absv)
                if text.hasSuffix(".0") { text = String(text.dropLast(2)) }
                coeff = "\(value < 0 ? "−" : "")\(text)"
            }
            let mag = coeff.replacingOccurrences(of: "^[−-]", with: "", options: .regularExpression)
            let signed = value < 0 ? "− \(mag.isEmpty && power != 0 ? "1" : (mag.isEmpty ? "0" : mag))" : (mag.isEmpty && power != 0 ? "1" : (mag.isEmpty ? "0" : mag))
            if power == 0 {
                terms.append(signed)
            } else if power == 1 {
                terms.append(signed == "1" ? "s" : "\(signed) s")
            } else {
                terms.append(signed == "1" ? "s^\(power)" : "\(signed) s^\(power)")
            }
        }
        if terms.isEmpty { return "0" }
        return terms.enumerated().map { index, term in
            if index == 0 { return term }
            return term.hasPrefix("−") ? term : "+ \(term)"
        }.joined(separator: " ")
    }

    public static func formatTransferFunction(_ tf: ControlTransferFunction) -> String {
        "(\(formatPolynomial(tf.numerator))) / (\(formatPolynomial(tf.denominator)))"
    }

    public static func formatFinite(_ value: Double?, digits: Int = 2, suffix: String = "") -> String {
        guard let value, value.isFinite else { return "—" }
        return "\(String(format: "%.\(digits)f", value))\(suffix)"
    }

    // MARK: High-level lab analyses

    public static func stepTune(
        plant: ControlTransferFunction,
        mode: ControlControllerMode,
        gains: ControlPidGains,
        duration: Double,
        compare: Bool = false
    ) throws -> ControlStepResult {
        guard duration.isFinite, duration > 0 else { throw CalcError.nonPositive("Duration") }
        try validateGains(gains, mode: mode)
        let samples = 320
        let dt = duration / Double(samples)
        let openSamples = try simulateStep(plant, duration: duration, dt: dt)
        let closedTF: ControlTransferFunction
        let closedSamples: [ControlStepSample]
        if mode == .open {
            closedTF = plant
            closedSamples = openSamples
        } else {
            let controller = pidTransferFunction(gainsForMode(mode, gains))
            closedTF = closedLoopTransferFunction(seriesTransferFunction(controller, plant))
            closedSamples = try simulateStep(closedTF, duration: duration, dt: dt)
        }
        let diverged = closedSamples.contains { !$0.y.isFinite || abs($0.y) > 1e6 }
        let stable = isStable(closedTF) && !diverged
        let metrics = stable ? computePerformance(closedSamples, finalValue: dcGain(closedTF)) : nil
        let formula: String
        switch mode {
        case .open:
            formula = "Open loop: Y(s) = G(s) · 1/s"
        case .p:
            formula = "T(s) = Kp G / (1 + Kp G)"
        case .pi:
            formula = "C(s) = Kp + Ki/s    T = CG / (1 + CG)"
        case .pid:
            formula = "C(s) = Kp + Ki/s + Kd s    T = CG / (1 + CG)"
        }
        var comparison: [ControlCompareTrace] = []
        if compare {
            comparison = try compareControllers(
                plant: plant,
                gains: gains,
                duration: duration,
                openSamples: openSamples
            )
        }
        return ControlStepResult(
            mode: mode,
            gains: gainsForMode(mode, gains),
            stable: stable,
            diverged: diverged,
            metrics: metrics,
            closedLoop: closedSamples.map { PlotPoint(x: $0.t, y: $0.y) },
            openLoop: openSamples.map { PlotPoint(x: $0.t, y: $0.y) },
            closedLoopTF: closedTF,
            formula: compare
                ? "Overlay Open / P / PI / PID on the same unit step. Ziegler–Nichols fills Kp, Ki, Kd — then Calculate again."
                : formula,
            comparison: comparison
        )
    }

    /// Open, P, PI, and PID on one time axis so tunings can be compared.
    public static func compareControllers(
        plant: ControlTransferFunction,
        gains: ControlPidGains,
        duration: Double,
        openSamples: [ControlStepSample]? = nil
    ) throws -> [ControlCompareTrace] {
        let dt = duration / 320
        let open = try openSamples ?? simulateStep(plant, duration: duration, dt: dt)
        var traces: [ControlCompareTrace] = []
        for mode in [ControlControllerMode.open, .p, .pi, .pid] {
            let samples: [ControlStepSample]
            let tf: ControlTransferFunction
            if mode == .open {
                samples = open
                tf = plant
            } else {
                let filled = ControlPidGains(
                    kp: gains.kp,
                    ki: mode == .p ? 0 : (gains.ki.isFinite ? gains.ki : 0),
                    kd: mode == .pid ? (gains.kd.isFinite ? gains.kd : 0) : 0
                )
                try validateGains(filled, mode: mode)
                let controller = pidTransferFunction(gainsForMode(mode, filled))
                tf = closedLoopTransferFunction(seriesTransferFunction(controller, plant))
                samples = try simulateStep(tf, duration: duration, dt: dt)
            }
            let diverged = samples.contains { !$0.y.isFinite || abs($0.y) > 1e6 }
            let stable = isStable(tf) && !diverged
            traces.append(ControlCompareTrace(
                mode: mode,
                gains: gainsForMode(mode, gains),
                stable: stable,
                metrics: stable ? computePerformance(samples, finalValue: dcGain(tf)) : nil,
                samples: samples.map { PlotPoint(x: $0.t, y: $0.y) }
            ))
        }
        return traces
    }

    public static func bodeAnalysis(
        plant: ControlTransferFunction,
        loopGain: Double = 1
    ) throws -> ControlBodeResult {
        guard loopGain.isFinite, loopGain >= 0 else { throw CalcError.outOfRange("Loop gain K must be zero or positive.") }
        let openLoop = seriesTransferFunction(
            ControlTransferFunction(numerator: [loopGain], denominator: [1]),
            plant
        )
        let closed = closedLoopTransferFunction(openLoop)
        let range = sweepRange(openLoop)
        let count = pointCount(range, perDecade: 34)
        // K is in the open-loop line, so ωc sits where that line crosses 0 dB.
        let bode = bodeResponse(openLoop, minOmega: range.min, maxOmega: range.max, points: count)
        let closedBode = bodeResponse(closed, minOmega: range.min, maxOmega: range.max, points: count)
        let margins = computeMargins(bodeResponse(openLoop, minOmega: range.min, maxOmega: range.max, points: pointCount(range, perDecade: 200)))
        let stable = isStable(closed)
        let omegaB = stable
            ? closedLoopBandwidth(openLoop, minOmega: range.min, maxOmega: range.max * 10, points: pointCount(range, perDecade: 80))
            : nil
        let relative: String
        // The poles decide. A margin read off one crossing can look fine on an unstable loop.
        if !stable {
            relative = "The closed loop is unstable at this gain, so it will not settle."
        } else if let pm = margins.phaseMarginDeg {
            if pm < 30 {
                relative = "Thin phase margin: expect ringing and a long settle."
            } else if pm < 60 {
                relative = "Moderate phase margin: a usable but still lively loop."
            } else {
                relative = "Comfortable phase margin: the closed loop should look well damped."
            }
        } else {
            relative = "|KG| never crosses 1, so there is no phase margin to read. The closed loop is stable."
        }
        return ControlBodeResult(
            magnitude: bode.map { PlotPoint(x: $0.omega, y: $0.magnitudeDb) },
            phase: bode.map { PlotPoint(x: $0.omega, y: $0.phaseDeg) },
            closedMagnitude: closedBode.map { PlotPoint(x: $0.omega, y: $0.magnitudeDb) },
            margins: margins,
            bandwidth: omegaB,
            closedLoopStable: stable,
            relativeStability: relative,
            formula: "PM = 180° + ∠G(jωc)    GM = −|G(jωpc)|dB    ωb : |T| = |T(0)|/√2"
        )
    }

    public static func leadDesign(
        plant: ControlTransferFunction,
        phaseDeg: Double,
        omega: Double,
        duration: Double
    ) throws -> ControlLeadResult {
        let designed = try designLeadPhaseBump(phaseDeg: phaseDeg, omega: omega)
        let parts = leadNetworkParts(alpha: designed.alpha, timeConstant: designed.timeConstant)
        let compensated = seriesTransferFunction(designed.tf, plant)
        let closedPlant = closedLoopTransferFunction(plant)
        let closedLead = closedLoopTransferFunction(compensated)
        let dt = duration / 280
        let plantStep = try simulateStep(closedPlant, duration: duration, dt: dt)
        let leadStep = try simulateStep(closedLead, duration: duration, dt: dt)
        return ControlLeadResult(
            alpha: designed.alpha,
            timeConstant: designed.timeConstant,
            compensator: designed.tf,
            display: formatTransferFunction(designed.tf),
            parts: parts,
            plantStep: plantStep.map { PlotPoint(x: $0.t, y: $0.y) },
            leadStep: leadStep.map { PlotPoint(x: $0.t, y: $0.y) },
            plantMetrics: performance(closedPlant, plantStep),
            leadMetrics: performance(closedLead, leadStep),
            formula: "α = (1 − sin φ) / (1 + sin φ)    T = 1 / (ωm √α)    Gc = (T s + 1) / (α T s + 1)"
        )
    }

    public static func simulateStep(
        _ tf: ControlTransferFunction,
        duration: Double,
        dt: Double
    ) throws -> [ControlStepSample] {
        guard duration.isFinite, duration > 0 else { throw CalcError.nonPositive("Duration") }
        guard dt.isFinite, dt > 0 else { throw CalcError.nonPositive("Time step") }
        let system = transferFunctionToStateSpace(tf)
        return simulateStateSpaceStep(system, duration: duration, dt: dt)
    }

    /// No overshoot or settling to report for a loop that never settles.
    private static func performance(_ closedLoop: ControlTransferFunction, _ samples: [ControlStepSample]) -> ControlPerformance {
        guard isStable(closedLoop) else {
            return ControlPerformance(riseTime: nil, peakTime: nil, overshoot: .nan, settlingTime: nil, steadyStateError: .nan, finalValue: .nan)
        }
        return computePerformance(samples, finalValue: dcGain(closedLoop))
    }

    /// Rise, overshoot, and settling are measured from where the response settles. The distance from
    /// `target` to there is the steady-state error.
    public static func computePerformance(
        _ samples: [ControlStepSample],
        target: Double = 1,
        finalValue settled: Double? = nil
    ) -> ControlPerformance {
        let finalValue = settled.flatMap { $0.isFinite ? $0 : nil } ?? samples.last?.y ?? 0
        let reference = abs(finalValue) > controlEpsilon ? finalValue : target
        let shape = samples.map { ControlStepSample(t: $0.t, y: $0.y / reference) }
        let riseStart = shape.first { $0.y >= 0.1 }?.t
        let riseEnd = shape.first { $0.y >= 0.9 }?.t
        let peak = shape.max(by: { $0.y < $1.y }) ?? ControlStepSample(t: 0, y: 0)
        var settlingTime: Double? = shape.first?.t
        if let last = shape.lastIndex(where: { abs($0.y - 1) > 0.02 }) {
            settlingTime = last + 1 < shape.count ? shape[last + 1].t : nil
        }
        return ControlPerformance(
            riseTime: riseStart.flatMap { start in riseEnd.map { $0 - start } },
            peakTime: peak.t,
            overshoot: max(0, (peak.y - 1) * 100),
            settlingTime: settlingTime,
            steadyStateError: abs(target - finalValue),
            finalValue: finalValue
        )
    }

    public static func transferFunctionToStateSpace(_ tf: ControlTransferFunction) -> ControlStateSpace {
        let leading = droppingLeadingZeros(tf.denominator).first ?? 1
        let lead = leading == 0 ? 1 : leading
        let denominator = normalizePolynomial(tf.denominator)
        let numerator = padPolynomial(tf.numerator.map { $0 / lead }, size: denominator.count)
        let order = denominator.count - 1
        if order < 1 {
            let d = numerator.last ?? 0
            let den = denominator.last ?? 1
            return ControlStateSpace(a: [[0]], b: [[0]], c: [[0]], d: [[d / den]])
        }
        var a = Array(repeating: Array(repeating: 0.0, count: order), count: order)
        for row in 0..<(order - 1) {
            a[row][row + 1] = 1
        }
        let trailing = denominator.dropFirst().map { -$0 }
        a[order - 1] = Array(trailing.reversed())
        var b = Array(repeating: [0.0], count: order)
        b[order - 1][0] = 1
        let direct = numerator[0]
        let adjusted = numerator.dropFirst().enumerated().map { index, value in
            value - direct * denominator[index + 1]
        }
        let c = [Array(adjusted.reversed())]
        let d = [[direct]]
        return ControlStateSpace(a: a, b: b, c: c, d: d)
    }
}

public struct ControlStateSpace: Equatable, Sendable {
    public var a: [[Double]]
    public var b: [[Double]]
    public var c: [[Double]]
    public var d: [[Double]]

    public init(a: [[Double]], b: [[Double]], c: [[Double]], d: [[Double]]) {
        self.a = a
        self.b = b
        self.c = c
        self.d = d
    }
}

// MARK: - Internals

private func complexAdd(_ a: ControlComplex, _ b: ControlComplex) -> ControlComplex {
    ControlComplex(re: a.re + b.re, im: a.im + b.im)
}

private func complexSub(_ a: ControlComplex, _ b: ControlComplex) -> ControlComplex {
    ControlComplex(re: a.re - b.re, im: a.im - b.im)
}

private func complexMul(_ a: ControlComplex, _ b: ControlComplex) -> ControlComplex {
    ControlComplex(re: a.re * b.re - a.im * b.im, im: a.re * b.im + a.im * b.re)
}

private func complexDiv(_ a: ControlComplex, _ b: ControlComplex) -> ControlComplex {
    let denom = b.re * b.re + b.im * b.im
    if denom == 0 { return ControlComplex(re: .infinity, im: .infinity) }
    return ControlComplex(re: (a.re * b.re + a.im * b.im) / denom, im: (a.im * b.re - a.re * b.im) / denom)
}

private func zeros(_ rows: Int, _ cols: Int) -> [[Double]] {
    Array(repeating: Array(repeating: 0.0, count: cols), count: rows)
}

private func addMatrices(_ a: [[Double]], _ b: [[Double]]) -> [[Double]] {
    a.enumerated().map { rowIndex, row in
        row.enumerated().map { colIndex, value in
            value + (b[rowIndex][colIndex])
        }
    }
}

private func scaleMatrix(_ matrix: [[Double]], _ scalar: Double) -> [[Double]] {
    matrix.map { $0.map { $0 * scalar } }
}

private func multiplyMatrices(_ a: [[Double]], _ b: [[Double]]) -> [[Double]] {
    let rows = a.count
    let cols = b.first?.count ?? 0
    let inner = b.count
    var out = zeros(rows, cols)
    for row in 0..<rows {
        for col in 0..<cols {
            var sum = 0.0
            for index in 0..<inner {
                sum += a[row][index] * b[index][col]
            }
            out[row][col] = sum
        }
    }
    return out
}

/// e^M by scaling and squaring.
private func matrixExponential(_ matrix: [[Double]]) -> [[Double]] {
    let n = matrix.count
    let norm = matrix.map { $0.map(abs).reduce(0, +) }.max() ?? 0
    guard norm.isFinite else { return Array(repeating: Array(repeating: .nan, count: n), count: n) }
    let halvings = norm > 0.5 ? Int(log2(norm / 0.5).rounded(.up)) : 0
    let small = scaleMatrix(matrix, pow(0.5, Double(halvings)))
    var identity = zeros(n, n)
    for index in 0..<n { identity[index][index] = 1 }
    var sum = identity
    var term = identity
    for k in 1...16 {
        term = scaleMatrix(multiplyMatrices(term, small), 1 / Double(k))
        sum = addMatrices(sum, term)
    }
    for _ in 0..<halvings { sum = multiplyMatrices(sum, sum) }
    return sum
}

/// Response to a constant input. The step from one sample to the next is e^(A·dt), which is exact
/// for any dt, so a fast pole cannot make a slow plot blow up.
private func simulateStateSpaceStep(
    _ system: ControlStateSpace,
    duration: Double,
    dt: Double,
    inputAmplitude: Double = 1
) -> [ControlStepSample] {
    let n = system.a.count
    // Each state is the rate of the one before, so they differ by powers of the loop's speed.
    let speed = max(1e-30, (system.a.last ?? []).reversed().enumerated()
        .map { pow(abs($0.element), 1 / Double($0.offset + 1)) }.max() ?? 1)
    let scale = (0..<n).map { pow(speed, Double($0)) }
    var step = zeros(n + 1, n + 1)
    for row in 0..<n {
        for col in 0..<n { step[row][col] = system.a[row][col] * scale[col] / scale[row] * dt }
        step[row][n] = (system.b[row].first ?? 0) * inputAmplitude / scale[row] * dt
    }
    let advance = matrixExponential(step)
    let output = (0..<n).map { (system.c.first?[$0] ?? 0) * scale[$0] }
    let direct = (system.d.first?.first ?? 0) * inputAmplitude
    var state = Array(repeating: 0.0, count: n) + [1]
    var samples: [ControlStepSample] = []
    var index = 0
    while Double(index) * dt <= duration * (1 + 1e-9) {
        samples.append(ControlStepSample(t: Double(index) * dt, y: zip(output, state).map(*).reduce(direct, +)))
        state = advance.map { row in zip(row, state).map(*).reduce(0, +) }
        index += 1
    }
    return samples
}

private func suggestedDuration(for tf: ControlTransferFunction) -> Double {
    if tf.order <= 1 {
        let tau = abs(tf.denominator.first ?? 1)
        return max(8, tau * 6)
    }
    return 12
}

private func validateGains(_ gains: ControlPidGains, mode: ControlControllerMode) throws {
    guard gains.kp.isFinite else { throw CalcError.missing("Kp") }
    if mode == .pi || mode == .pid {
        guard gains.ki.isFinite else { throw CalcError.missing("Ki") }
    }
    if mode == .pid {
        guard gains.kd.isFinite else { throw CalcError.missing("Kd") }
    }
    guard gains.kp >= 0, gains.ki >= 0, gains.kd >= 0 else {
        throw CalcError.outOfRange("PID gains must be zero or positive.")
    }
}
