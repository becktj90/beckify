import Foundation

/// Spoken strings for shared result rows and number fields (#492). The SwiftUI components read
/// these so VoiceOver hears label, value, and units together, plus stale / optional / validation
/// state. Pure and Linux-testable; it is not a VoiceOver device pass.
public enum ToolAccessibilityText {
    /// Unit symbols spelled out for speech. Longest symbols are matched first.
    public static let spokenUnitNames: [String: String] = [
        "V": "volts", "mV": "millivolts", "µV": "microvolts", "kV": "kilovolts",
        "A": "amps", "mA": "milliamps", "µA": "microamps", "kA": "kiloamps",
        "W": "watts", "mW": "milliwatts", "kW": "kilowatts", "MW": "megawatts",
        "VA": "volt-amperes", "kVA": "kilovolt-amperes", "MVA": "megavolt-amperes",
        "VAR": "volt-amperes reactive", "kVAR": "kilovolt-amperes reactive",
        "Ω": "ohms", "mΩ": "milliohms", "kΩ": "kilohms", "MΩ": "megohms",
        "%": "percent", "Hz": "hertz", "kHz": "kilohertz", "MHz": "megahertz",
        "ft": "feet", "in": "inches", "in²": "square inches", "mm²": "square millimetres",
        "°C": "degrees Celsius", "°F": "degrees Fahrenheit",
        "µT": "microtesla", "dBFS": "decibels full scale", "dB": "decibels",
        "hp": "horsepower", "ea": "each", "kcmil": "kcmil", "AWG": "AWG",
    ]

    /// Spoken name for a bare unit (a `NumberField` unit), or the unit itself when unknown.
    public static func spokenUnit(_ unit: String) -> String {
        let trimmed = unit.trimmingCharacters(in: .whitespaces)
        return spokenUnitNames[trimmed] ?? trimmed
    }

    /// Spells out unit symbols that follow a number: "4.12 V (3.43 %)" → "4.12 volts (3.43 percent)".
    /// Text that is not a number + unit is left exactly as written.
    public static func spokenValue(_ value: String) -> String {
        let symbols = spokenUnitNames.keys.sorted { $0.count > $1.count }
            .map(NSRegularExpression.escapedPattern(for:))
            .joined(separator: "|")
        guard let regex = try? NSRegularExpression(pattern: "(?<=\\d) ?(\(symbols))(?=$|[\\s,;:)/])") else { return value }
        let ns = value as NSString
        var out = value
        for match in regex.matches(in: value, range: NSRange(location: 0, length: ns.length)).reversed() {
            let symbol = ns.substring(with: match.range(at: 1))
            guard let spoken = spokenUnitNames[symbol],
                  let range = Range(match.range, in: out) else { continue }
            out.replaceSubrange(range, with: " " + spoken)
        }
        return out
    }

    /// Wording shared with `StickyAnswerBar` so stale results sound the same everywhere.
    public static let staleSuffix = "Inputs changed — Calculate again."

    /// Hint on Copy / Save while they are disabled because the result is stale.
    public static let staleActionHint = "Result is stale. Calculate again first."

    /// One announcement for a result row: label, value, and units; stale results say so first.
    public static func resultRow(label: String, value: String, isStale: Bool) -> String {
        let core = "\(label): \(spokenValue(value))"
        return isStale ? "Stale result. \(core). \(staleSuffix)" : core
    }

    public struct FieldSpeech: Equatable, Sendable {
        public var label: String
        public var value: String
        public var hint: String
    }

    /// Number field speech: label with unit, the typed value or an empty / optional state, and a
    /// hint that leads with the validation message when one is showing.
    public static func numberField(
        title: String,
        unit: String,
        text: String,
        optional: Bool,
        errorMessage: String?,
        acceptsEngineeringSuffixes: Bool = false
    ) -> FieldSpeech {
        let unitName = spokenUnit(unit)
        let label = unitName.isEmpty ? title : "\(title), in \(unitName)"
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let value: String
        if typed.isEmpty {
            value = optional ? "Empty, optional" : "Empty"
        } else {
            value = unitName.isEmpty ? typed : "\(typed) \(unitName)"
        }
        var hintParts: [String] = []
        if let errorMessage, !errorMessage.trimmingCharacters(in: .whitespaces).isEmpty {
            hintParts.append("Error: \(errorMessage)")
        }
        hintParts.append(optional ? "Optional." : "Required.")
        if acceptsEngineeringSuffixes {
            hintParts.append("Suffixes such as k, M, m, u, n, and p are accepted.")
        }
        return FieldSpeech(label: label, value: value, hint: hintParts.joined(separator: " "))
    }
}
