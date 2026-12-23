import Foundation

/// Reads a job typed in plain words ("voltage drop 20A 120V 150ft") into the
/// values one calculator stores. Deterministic and offline. A number is used
/// only when it carries a unit; anything else is reported, never guessed.
public struct QuickEntry: Equatable, Sendable {
    public enum Kind: String, Sendable { case voltageDrop, wireAmpacity, motorFLA, ohmsLaw }
    public enum Quantity: String, Sendable { case volts, amps, ohms, feet, metres, horsepower }

    public let kind: Kind
    public let values: [Quantity: String]
    /// nil when the text did not say.
    public let system: ElectricalSystem?
    /// Words containing digits that were not understood.
    public let ignored: [String]

    private static let units: [String: Quantity] = [
        "v": .volts, "volt": .volts, "volts": .volts, "vac": .volts, "vdc": .volts,
        "a": .amps, "amp": .amps, "amps": .amps,
        "ohm": .ohms, "ohms": .ohms, "ω": .ohms,
        "ft": .feet, "feet": .feet, "foot": .feet, "'": .feet, "’": .feet,
        "m": .metres, "meter": .metres, "meters": .metres, "metre": .metres, "metres": .metres,
        "hp": .horsepower,
    ]

    private static func isNumber(_ text: String) -> Bool {
        text.range(of: #"^(\d+(\.\d+)?|\.\d+|(\d+-)?\d+/\d+)$"#, options: .regularExpression) != nil
    }

    public static func parse(_ query: String) -> QuickEntry? {
        var text = query.lowercased()
        // "1,200" is one thousand two hundred. Any other comma separates words.
        text = text.replacingOccurrences(of: #"(\d),(\d{3})(?!\d)"#, with: "$1$2", options: .regularExpression)
        var system: ElectricalSystem?
        let phases: [(ElectricalSystem, String)] = [
            (.threePhase, #"\b(3|three)[\s-]?(ph|phase|ø)(?![a-z])"#),
            (.singlePhase, #"\b(1|single|one)[\s-]?(ph|phase|ø)(?![a-z])"#),
            (.dc, #"\bdc\b|(?<=\d)\s?vdc\b"#),
        ]
        for (value, pattern) in phases where text.range(of: pattern, options: .regularExpression) != nil {
            system = value
            // Keep "vdc" so its number is still read as volts.
            if value != .dc { text = text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression) }
        }

        let words = text.split { $0.isWhitespace || $0 == "," || $0 == "@" }.map(String.init)
        var values: [Quantity: String] = [:]
        var clashes: Set<Quantity> = []
        var ignored: [String] = []
        var index = 0
        while index < words.count {
            let word = words[index]
            var found: (Quantity, String)?
            if isNumber(word), index + 1 < words.count, let unit = units[words[index + 1]] {
                found = (unit, word)
                index += 1
            } else if let split = word.lastIndex(where: { $0.isNumber }) {
                let number = String(word[...split])
                let suffix = String(word[word.index(after: split)...])
                if isNumber(number), let unit = units[suffix] {
                    found = (unit, number)
                } else {
                    ignored.append(word)
                }
            }
            if let (unit, number) = found {
                if values[unit] != nil { clashes.insert(unit) }
                values[unit] = number
            }
            index += 1
        }
        // Two different voltages (say) means we cannot know which was meant.
        for unit in clashes {
            if let number = values.removeValue(forKey: unit) { ignored.append("\(number) \(unit.rawValue)") }
        }
        guard !values.isEmpty else { return nil }

        func says(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        let kind: Kind
        if says(#"\bdrop\b|\bvd\b"#) {
            kind = .voltageDrop
        } else if values[.horsepower] != nil {
            kind = .motorFLA
        } else if says(#"\bampacity\b|\bwire (size|for|gauge)\b|\bwhat (size )?wire\b"#), values[.amps] != nil {
            kind = .wireAmpacity
        } else if says(#"\bohm'?s? law\b"#) || (values[.ohms] != nil && (values[.volts] != nil || values[.amps] != nil)) {
            kind = .ohmsLaw
        } else {
            return nil
        }

        let used: Set<Quantity>
        switch kind {
        case .voltageDrop: used = [.volts, .amps, .feet, .metres]
        case .wireAmpacity: used = [.amps]
        case .motorFLA: used = [.horsepower, .volts]
        case .ohmsLaw: used = [.volts, .amps, .ohms]
        }
        for (unit, number) in values where !used.contains(unit) { ignored.append("\(number) \(unit.rawValue)") }
        values = values.filter { used.contains($0.key) }
        guard !values.isEmpty else { return nil }
        return QuickEntry(kind: kind, values: values, system: system, ignored: ignored.sorted())
    }
}
