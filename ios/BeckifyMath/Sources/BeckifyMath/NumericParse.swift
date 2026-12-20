import Foundation

/// Locale-aware full-string decimal parse for calculator fields.
public enum NumericParse {
    /// Parses `raw` using `locale` decimal/grouping separators and sign symbols.
    /// Returns `nil` for empty input, non-finite values, leftover junk, or malformed tokens (`12.5.6`).
    public static func parse(_ raw: String, locale: Locale = .current) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let decimal = locale.decimalSeparator ?? "."
        // In comma-decimal locales (e.g. es_ES, de_DE, fr_FR), stored calculator defaults and pasted
        // engineering values often use a single "." decimal point ("12.5", "0.85", "1.250").
        // Parse those with POSIX dot-decimal first so "." is never rejected or misread as a
        // thousands separator, while multi-dot thousands strings ("1.000.000") still fall through
        // to the locale formatter.
        if decimal != ".", !trimmed.contains(decimal), trimmed.filter({ $0 == "." }).count == 1 {
            if let dotValue = parseStrict(trimmed, locale: Locale(identifier: "en_US_POSIX")) {
                return dotValue
            }
        }

        if let value = parseStrict(trimmed, locale: locale) {
            return value
        }

        // Also accept a single "," decimal in dot-decimal locales when it is clearly not a
        // 3-digit thousands group (e.g. "1,5" or "0,75" pasted from a European datasheet).
        if decimal == ".", !trimmed.contains("."), trimmed.filter({ $0 == "," }).count == 1 {
            let parts = trimmed.split(separator: ",", omittingEmptySubsequences: false)
            if parts.count == 2, parts[1].count != 3 {
                if let commaValue = parseStrict(trimmed, locale: Locale(identifier: "fr_FR")) {
                    return commaValue
                }
            }
        }

        return nil
    }

    private static func parseStrict(_ trimmed: String, locale: Locale) -> Double? {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.isLenient = false

        let decimal = formatter.decimalSeparator ?? locale.decimalSeparator ?? "."
        let grouping = formatter.groupingSeparator ?? locale.groupingSeparator ?? ","
        let plus = formatter.plusSign ?? "+"
        let minus = formatter.minusSign ?? "-"

        var allowed = CharacterSet.decimalDigits
        allowed.insert(charactersIn: "+-eE")
        allowed.insert(charactersIn: plus)
        allowed.insert(charactersIn: minus)
        allowed.insert(charactersIn: "\u{2212}\u{200E}\u{200F}")
        allowed.insert(charactersIn: decimal)
        if !grouping.isEmpty {
            allowed.insert(charactersIn: grouping)
        }
        guard trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return nil
        }
        guard isSingleNumericToken(trimmed, decimal: decimal, grouping: grouping, plus: plus, minus: minus) else {
            return nil
        }

        guard let number = formatter.number(from: trimmed) else { return nil }
        let value = number.doubleValue
        guard value.isFinite else { return nil }
        return value
    }

    /// Parses a decimal the same way as `parse`, then a single engineering suffix.
    /// `10k` and `10K` are 10×10³, `0.1u` / `0.1µ` / `0.1μ` are 0.1×10⁻⁶, `2.2n` is 2.2×10⁻⁹.
    /// `M` is mega and `m` is milli. Trailing junk (`12.5abc`) is still rejected.
    public static func parseEngineering(_ raw: String, locale: Locale = .current) -> Double? {
        if let plain = parse(raw, locale: locale) { return plain }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let suffix = trimmed.last else { return nil }
        let factor: Double
        switch suffix {
        case "T": factor = 1e12
        case "G": factor = 1e9
        case "M": factor = 1e6
        case "k", "K": factor = 1e3
        case "m": factor = 1e-3
        case "u", "µ", "μ": factor = 1e-6
        case "n": factor = 1e-9
        case "p": factor = 1e-12
        default: return nil
        }
        let head = String(trimmed.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let base = parse(head, locale: locale) else { return nil }
        let value = base * factor
        guard value.isFinite else { return nil }
        return value
    }

    /// Rejects prefix matches that NumberFormatter still accepts (`12.5.6`, `1e2e3`, `1,,2`, `1-2`, `1e+`).
    private static func isSingleNumericToken(
        _ raw: String,
        decimal: String,
        grouping: String,
        plus: String,
        minus: String
    ) -> Bool {
        let bidi = CharacterSet(charactersIn: "\u{200E}\u{200F}")
        let cleaned = String(raw.unicodeScalars.filter { !bidi.contains($0) })
        guard !cleaned.isEmpty else { return false }
        if !grouping.isEmpty, cleaned.contains(grouping + grouping) {
            return false
        }

        let signStrings = Set(["+", "-", "\u{2212}", plus, minus].filter { !$0.isEmpty })
        func stripLeadingSign(_ s: Substring) -> Substring {
            for sign in signStrings {
                if s.hasPrefix(sign) {
                    return s.dropFirst(sign.count)
                }
            }
            return s
        }
        func containsSign(_ s: Substring) -> Bool {
            for sign in signStrings {
                if s.contains(sign) { return true }
            }
            return false
        }

        let expSplit = cleaned.split(whereSeparator: { $0 == "e" || $0 == "E" })
        let expCount = cleaned.unicodeScalars.filter { $0 == "e" || $0 == "E" }.count
        if expCount > 1 { return false }
        if expCount == 1 && expSplit.count != 2 { return false }

        let mantissa = stripLeadingSign(expSplit[0])
        guard !mantissa.isEmpty, !containsSign(mantissa) else { return false }
        guard mantissa.unicodeScalars.contains(where: { CharacterSet.decimalDigits.contains($0) }) else {
            return false
        }
        if !decimal.isEmpty {
            let parts = String(mantissa).components(separatedBy: decimal)
            if parts.count > 2 { return false }
        }

        if expCount == 1 {
            let exponent = stripLeadingSign(expSplit[1])
            guard !exponent.isEmpty, !containsSign(exponent) else { return false }
            guard exponent.unicodeScalars.allSatisfy({ CharacterSet.decimalDigits.contains($0) }) else {
                return false
            }
        }

        return true
    }
}
