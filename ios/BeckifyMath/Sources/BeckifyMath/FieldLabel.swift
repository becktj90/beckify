import Foundation

/// Small-caps style labels that leave symbols alone. Capital letters change what a symbol means:
/// µᵣ becomes Mᵣ, θJA becomes ΘJA, Vin becomes VIN.
public enum FieldLabel {
    private static let symbols: Set<String> = [
        "Voc", "Isc", "Ca", "La", "Vmax", "Imax", "Ci", "Li", "Po", "Pi", "Ccable", "Lcable",
        "Vin", "Vout", "Vref", "Vf", "Vrms", "Vp", "Vm", "Vcm", "Iadj", "Is",
        "Rin", "Rf", "Rg", "Rs", "Rds", "Tj", "fs", "fc",
        "kVA", "kW", "kWh", "kVAR", "kcmil", "DoD", "$/kft", "$/kWh",
    ]

    public static func caps(_ title: String) -> String {
        title.split(separator: " ", omittingEmptySubsequences: false)
            .enumerated()
            .map { index, word in isSymbol(String(word), isFirst: index == 0) ? String(word) : word.uppercased() }
            .joined(separator: " ")
    }

    private static func isSymbol(_ word: String, isFirst: Bool) -> Bool {
        let bare = word.trimmingCharacters(in: CharacterSet(charactersIn: "(),.:;"))
        guard !bare.isEmpty else { return false }
        // "Is" opens a question more often than it names a saturation current.
        if bare == "Is" { return !isFirst }
        if symbols.contains(bare) { return true }
        if bare.count == 1, bare != "a", bare == bare.lowercased(), bare != bare.uppercased() { return true }
        return bare.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x00B5, 0x0370...0x03FF: return true // µ and Greek
            case 0x1D62...0x1D6A, 0x2080...0x209C: return true // subscripts
            default: return false
            }
        }
    }
}

public enum EnglishOrdinal {
    /// 1st, 2nd, 3rd, 4th, 11th, 21st.
    public static func text(_ number: Int) -> String {
        let tens = abs(number) % 100
        guard !(11...13).contains(tens) else { return "\(number)th" }
        switch tens % 10 {
        case 1: return "\(number)st"
        case 2: return "\(number)nd"
        case 3: return "\(number)rd"
        default: return "\(number)th"
        }
    }
}

/// The unit that keeps a time axis readable: 2 µs instead of 0.000002 s.
public struct PlotTimeScale: Equatable, Sendable {
    public var unit: String
    public var perSecond: Double

    public init(unit: String, perSecond: Double) {
        self.unit = unit
        self.perSecond = perSecond
    }

    public static func fitting(_ seconds: Double) -> PlotTimeScale {
        guard seconds.isFinite, seconds > 0, seconds < 1 else { return PlotTimeScale(unit: "s", perSecond: 1) }
        if seconds >= 1e-3 { return PlotTimeScale(unit: "ms", perSecond: 1e3) }
        if seconds >= 1e-6 { return PlotTimeScale(unit: "µs", perSecond: 1e6) }
        return PlotTimeScale(unit: "ns", perSecond: 1e9)
    }
}
