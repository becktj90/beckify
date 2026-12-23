import Foundation

/// Deterministic offline search shared by the toolbox, pin editor and saved jobs.
public struct WorkspaceSearch {
    private let phrase: String
    private let words: [String]
    public var isEmpty: Bool { phrase.isEmpty }

    public init(_ query: String) {
        phrase = Self.normalize(query)
        words = phrase.split(separator: " ").map(String.init)
    }

    private static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .widthInsensitive, .caseInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
            .split { $0.isWhitespace || "-–—‑_/".contains($0) }
            .joined(separator: " ")
    }

    /// All terms must match, in any order. Exact titles win over aliases and
    /// descriptions. Break ties in catalog order so lists remain stable.
    public func score(title: String, details: String) -> Int? {
        guard !isEmpty else { return 0 }
        let name = Self.normalize(title)
        if name == phrase { return 500 }
        if name.hasPrefix(phrase) { return 400 }
        if name.contains(phrase) { return 300 }
        if words.allSatisfy({ name.contains($0) }) { return 250 }
        let rest = Self.normalize(details)
        if rest.contains(phrase) { return 200 }
        guard words.allSatisfy({ name.contains($0) || rest.contains($0) }) else { return nil }
        return 100 + words.filter { name.contains($0) }.count
    }
}
