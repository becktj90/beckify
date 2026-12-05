import Foundation

/// Input validation failures shared by every calculator.
public enum CalcError: Error, Equatable, Sendable {
    case missing(String)
    case nonPositive(String)
    case outOfRange(String)
    case needTwoOfThree
    case notListed(String)

    public var message: String {
        switch self {
        case .missing(let name):
            return "Need \(name). Type a number — this tool will not guess a blank."
        case .nonPositive(let name):
            return "\(name) must be greater than zero. Zero, negatives, and empty are not usable here."
        case .outOfRange(let detail):
            return detail
        case .needTwoOfThree:
            return "Enter any two of voltage, current, or resistance. Leave the one you want solved blank."
        case .notListed(let detail):
            return detail
        }
    }
}

public enum ElectricalSystem: String, Codable, CaseIterable, Sendable, Hashable {
    case dc
    case singlePhase
    case threePhase

    public var displayName: String {
        switch self {
        case .dc: return "DC"
        case .singlePhase: return "1Ø AC"
        case .threePhase: return "3Ø AC"
        }
    }

    /// Phase multiplier used in apparent-power formulas. DC and 1Ø are 1; 3Ø is √3.
    public var phaseMultiplier: Double {
        self == .threePhase ? Foundation.sqrt(3.0) : 1.0
    }

    /// Voltage-drop path multiplier. 1Ø / DC loop is 2; 3Ø is √3.
    public var voltageDropMultiplier: Double {
        self == .threePhase ? Foundation.sqrt(3.0) : 2.0
    }
}

public enum ConductorMaterial: String, Codable, CaseIterable, Sendable, Hashable {
    case copper
    case aluminum

    public var displayName: String {
        switch self {
        case .copper: return "Copper"
        case .aluminum: return "Aluminum"
        }
    }

    /// Field K at about 75 °C (Ω·CM/ft): ≈12.9 copper, ≈21.2 aluminum.
    /// Approximate effective resistivity for a quick VD estimate. Not Chapter 9
    /// Table 9 — that table is AC impedance. Large or long feeders want Table 8 R
    /// plus Table 9 X.
    public var resistivityK: Double {
        switch self {
        case .copper: return 12.9
        case .aluminum: return 21.2
        }
    }
}

/// Chapter 9 Table 4 raceway families transcribed for fill checks.
public enum RacewayKind: String, Codable, CaseIterable, Sendable, Hashable {
    case emt
    case imc
    case rmc
    case pvc40
    case pvc80
    case ent
    case fmc
    case lfmc

    public var displayName: String {
        switch self {
        case .emt: return "EMT"
        case .imc: return "IMC"
        case .rmc: return "RMC"
        case .pvc40: return "PVC Sch 40"
        case .pvc80: return "PVC Sch 80"
        case .ent: return "ENT"
        case .fmc: return "FMC"
        case .lfmc: return "LFMC"
        }
    }
}

/// Chapter 9 Table 5 insulation families used for conductor area.
public enum ConductorInsulationKind: String, Codable, CaseIterable, Sendable, Hashable {
    case thhn
    case xhhw
    case rhw

    public var displayName: String {
        switch self {
        case .thhn: return "THHN / THWN-2"
        case .xhhw: return "XHHW / XHHW-2"
        case .rhw: return "RHH / RHW / RHW-2"
        }
    }
}

public enum Positive {
    public static func require(_ value: Double, name: String) throws -> Double {
        guard value.isFinite, value > 0 else { throw CalcError.nonPositive(name) }
        return value
    }
}

public enum WholeCount {
    /// Positive integer with no fractional part (e.g. conductor count).
    public static func parse(_ value: Double, name: String) throws -> Int {
        guard value.isFinite, value >= 1 else { throw CalcError.nonPositive(name) }
        let whole = value.rounded(.towardZero)
        guard value == whole else {
            throw CalcError.outOfRange("\(name) must be a whole number.")
        }
        guard let count = Int(exactly: whole) else {
            throw CalcError.outOfRange("\(name) is out of range.")
        }
        return count
    }
}

/// Crash-proof `Int(Double)` for values that come from typed input, saved state or a server.
///
/// `Int(Double)` traps (crashes the app) for NaN, ±infinity and anything beyond `Int.max`,
/// and a field can easily hold `1e19` or twenty typed digits. `SafeInt` rounds with the requested
/// rule, maps NaN to 0 and saturates at ±`limit`. The limit is far above any real count (conductors,
/// turns, teeth, quantities) so downstream validation still rejects the value with its normal
/// "out of range" message, and it is small enough that products of two clamped values cannot overflow.
public enum SafeInt {
    /// Largest magnitude `SafeInt` returns.
    public static let limit = 1_000_000_000

    public static func value(_ x: Double, _ rule: FloatingPointRoundingRule = .towardZero) -> Int {
        guard !x.isNaN else { return 0 }
        let rounded = x.rounded(rule)
        if rounded >= Double(limit) { return limit }
        if rounded <= -Double(limit) { return -limit }
        return Int(rounded)
    }

    /// Nearest integer, halves away from zero (same as `Int(x.rounded())`).
    public static func rounded(_ x: Double) -> Int { value(x, .toNearestOrAwayFromZero) }
    public static func ceiling(_ x: Double) -> Int { value(x, .up) }
    public static func floor(_ x: Double) -> Int { value(x, .down) }

    /// Typed whole-number count for a calculator field. Missing/NaN input becomes 0 (so the tool's usual
    /// "missing" or "must be positive" message still fires); infinity or anything above `max` throws,
    /// instead of being silently changed to a different value or driving a huge search loop.
    public static func count(_ x: Double?, name: String, max: Int) throws -> Int {
        guard let x, !x.isNaN else { return 0 }
        guard x.isFinite, x.rounded(.towardZero) <= Double(max) else {
            throw CalcError.outOfRange("\(name) is too large (maximum \(max)).")
        }
        return value(x)
    }

    /// Whole-number text for display. Unlike `rounded`, it never changes the magnitude: every value that fits an
    /// `Int` prints exactly, larger finite values print as full digits (below 1e21) or scientific notation,
    /// and NaN/infinity show "—".
    public static func wholeText(_ x: Double) -> String {
        guard x.isFinite else { return "—" }
        let r = x.rounded(.toNearestOrAwayFromZero)
        if let exact = Int(exactly: r) { return String(exact) }
        if abs(r) < 1e21 { return String(format: "%.0f", r) }
        return String(format: "%.6g", r)
    }
}
