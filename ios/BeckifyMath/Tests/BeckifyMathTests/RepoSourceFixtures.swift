import Foundation
import XCTest

/// Reads committed repo files (listing doc, app catalog source) so Linux tests can catch drift
/// between the App Store listing and the shipped iOS catalog. The app target is not linked here,
/// so the catalog is parsed from `ios/Beckify/Models/ToolboxCatalog.swift` source text.
enum RepoSourceFixtures {
    static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // BeckifyMathTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // BeckifyMath
            .deletingLastPathComponent() // ios
    }

    static func text(_ relativePath: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }

    // MARK: - App Store listing (ios/docs/APP_STORE.md)

    static func appStoreDoc() throws -> String {
        try text("docs/APP_STORE.md")
    }

    /// The listing Description block: from `**Description:**` up to the Keywords heading.
    static func listingDescription() throws -> String {
        let doc = try appStoreDoc()
        guard let start = doc.range(of: "**Description:**"),
              let end = doc.range(of: "**Keywords", range: start.upperBound..<doc.endIndex) else {
            XCTFail("APP_STORE.md lost its **Description:** / **Keywords** headings")
            return ""
        }
        return String(doc[start.upperBound..<end.lowerBound])
    }

    /// Every `• ` bullet in the Description, trimmed.
    static func listingBullets() throws -> [String] {
        try listingDescription()
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("• ") }
            .map { String($0.dropFirst(2)) }
    }

    // MARK: - App catalog (ios/Beckify/Models/ToolboxCatalog.swift)

    struct CatalogTool: Equatable {
        var id: String
        var title: String
        var subtitle: String
        var synonyms: [String]

        /// Same blob as `ToolDefinition.searchBlob` in the app.
        var searchBlob: String {
            ([title, subtitle] + synonyms).joined(separator: " ").lowercased()
        }
    }

    struct Catalog {
        /// Every `ToolID` case, including retired ids kept for saved jobs.
        var toolIDCases: [String]
        /// `ToolboxCatalog.tools` — what the home grid and in-app search list.
        var listed: [CatalogTool]
        /// `ToolboxCatalog.hiddenTools` — deep-link / saved-job ids that stay off the grid.
        var hidden: [CatalogTool]
    }

    /// Removes Swift `//` and nested `/* */` comments, leaving string literals intact.
    static func strippingComments(_ text: String) -> String {
        let chars = Array(text)
        var out = ""
        var i = 0
        var inString = false
        while i < chars.count {
            let c = chars[i]
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            if inString {
                out.append(c)
                if c == "\\", let next { out.append(next); i += 2; continue }
                if c == "\"" { inString = false }
                i += 1
            } else if c == "/", next == "/" {
                while i < chars.count, chars[i] != "\n" { i += 1 }
            } else if c == "/", next == "*" {
                var depth = 1
                i += 2
                while i < chars.count, depth > 0 {
                    if chars[i] == "/", i + 1 < chars.count, chars[i + 1] == "*" { depth += 1; i += 2; continue }
                    if chars[i] == "*", i + 1 < chars.count, chars[i + 1] == "/" { depth -= 1; i += 2; continue }
                    i += 1
                }
            } else {
                if c == "\"" { inString = true }
                out.append(c)
                i += 1
            }
        }
        return out
    }

    static func catalog() throws -> Catalog {
        let source = Self.strippingComments(try text("Beckify/Models/ToolboxCatalog.swift"))
        guard let enumStart = source.range(of: "enum ToolID:"),
              let enumEnd = source.range(of: "var id: String", range: enumStart.upperBound..<source.endIndex) else {
            XCTFail("ToolboxCatalog.swift lost `enum ToolID`")
            return Catalog(toolIDCases: [], listed: [], hidden: [])
        }
        let cases = matches(#"(?m)^\s*case (\w+)\s*$"#, in: String(source[enumStart.upperBound..<enumEnd.lowerBound]))
            .map { $0[1] }

        guard let toolsStart = source.range(of: "static let tools: [ToolDefinition] = ["),
              let hiddenStart = source.range(of: "private static let hiddenTools: [ToolDefinition] = ["),
              let hiddenEnd = source.range(of: "private static var allTools", range: hiddenStart.upperBound..<source.endIndex) else {
            XCTFail("ToolboxCatalog.swift lost `tools` / `hiddenTools`")
            return Catalog(toolIDCases: cases, listed: [], hidden: [])
        }
        // `tools` ends at its closing `]` before the next static member; parse up to `hiddenTools`.
        let listed = parseDefinitions(String(source[toolsStart.upperBound..<hiddenStart.lowerBound]))
        let hidden = parseDefinitions(String(source[hiddenStart.upperBound..<hiddenEnd.lowerBound]))
        return Catalog(toolIDCases: cases, listed: listed, hidden: hidden)
    }

    static func parseDefinitions(_ text: String) -> [CatalogTool] {
        let pattern = #"ToolDefinition\(\s*id: \.(\w+),\s*kind: \.\w+,\s*title: "((?:[^"\\]|\\.)*)",\s*subtitle: "((?:[^"\\]|\\.)*)",\s*symbol: "[^"]*",\s*synonyms: \[([^\]]*)\]"#
        return matches(pattern, in: text).map { groups in
            let synonyms = matches(#""((?:[^"\\]|\\.)*)""#, in: groups[4]).map { unescape($0[1]) }
            return CatalogTool(id: groups[1], title: unescape(groups[2]), subtitle: unescape(groups[3]), synonyms: synonyms)
        }
    }

    private static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: #"\""#, with: "\"").replacingOccurrences(of: #"\\"#, with: "\\")
    }

    static func matches(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { match in
            (0..<match.numberOfRanges).map { i in
                let r = match.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }
}
