import Foundation

/// A voice installed on the phone, as much of it as choosing one needs.
public struct NavSystemVoice: Equatable, Sendable {
    /// Apple's quality levels. Anything above `standard` is a download the
    /// owner makes in iOS Settings; an app cannot fetch one.
    public enum Tier: Int, Sendable { case standard, enhanced, premium }

    public var id: String
    public var name: String
    public var language: String
    public var tier: Tier
    public var isMale: Bool
    public var isNoveltyOrPersonal: Bool

    public init(id: String, name: String, language: String, tier: Tier, isMale: Bool, isNoveltyOrPersonal: Bool) {
        self.id = id
        self.name = name
        self.language = language
        self.tier = tier
        self.isMale = isMale
        self.isNoveltyOrPersonal = isNoveltyOrPersonal
    }

    /// Lower, unhurried American voices that sit closest to Ray's.
    private static let nearRay = ["evan", "nathan", "tom"]

    /// The voice to read street names beside a recorded one: best quality
    /// first, then the closest to Ray. Nil when only standard voices are
    /// installed, which leaves iOS to use its own default.
    public static func best(of voices: [NavSystemVoice]) -> NavSystemVoice? {
        voices
            .filter { $0.language == "en-US" && $0.tier != .standard && !$0.isNoveltyOrPersonal }
            .min { $0.rank.lexicographicallyPrecedes($1.rank) || ($0.rank == $1.rank && $0.id < $1.id) }
    }

    private var rank: [Int] {
        let first = name.lowercased().split(separator: " ").first.map(String.init) ?? ""
        return [-tier.rawValue, isMale ? 0 : 1, Self.nearRay.firstIndex(of: first) ?? Self.nearRay.count]
    }
}

/// How the system voice reads something.
public struct NavDelivery: Equatable, Sendable {
    /// Against the system's normal rate.
    public var rate: Double
    public var pitch: Double
    public var pauseBefore: TimeInterval
    public var pauseAfter: TimeInterval

    /// A whole prompt, read as iOS would.
    public static let sentence = NavDelivery(rate: 1, pitch: 1, pauseBefore: 0, pauseAfter: 0)

    /// A street name inside a recorded prompt: a little slower and lower than
    /// normal, with a short breath where it meets a recording.
    public static func name(afterClip: Bool, beforeClip: Bool) -> NavDelivery {
        NavDelivery(rate: 0.92, pitch: 0.92, pauseBefore: afterClip ? 0.08 : 0, pauseAfter: beforeClip ? 0.08 : 0)
    }
}

/// Map abbreviations as words. A voice left to guess reads "Dr" as "Doctor"
/// and cannot read "Cswy" at all.
public enum SpokenRoad {
    private static let directions = [
        "N": "North", "S": "South", "E": "East", "W": "West",
        "NE": "Northeast", "NW": "Northwest", "SE": "Southeast", "SW": "Southwest",
    ]
    private static let kinds = [
        "St": "Street", "Dr": "Drive", "Rd": "Road", "Ave": "Avenue", "Blvd": "Boulevard", "Ln": "Lane", "Ct": "Court",
        "Cir": "Circle", "Pl": "Place", "Ter": "Terrace", "Trl": "Trail", "Pkwy": "Parkway", "Hwy": "Highway",
        "Cswy": "Causeway", "Expy": "Expressway", "Tpke": "Turnpike", "Sq": "Square", "Brg": "Bridge", "Plz": "Plaza",
        "Aly": "Alley", "Xing": "Crossing", "Jr": "Junior", "Mt": "Mount", "Ft": "Fort",
    ]
    private static let routes = ["SR-": "State Road ", "CR-": "County Road ", "US-": "U.S. "]

    public static func text(_ written: String) -> String {
        let words = written.split(separator: " ").map(String.init)
        let bare = words.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,;")) }
        return words.indices.map { index -> String in
            let word = bare[index]
            guard let spoken = spoken(word, at: index, in: bare, endsClause: words[index].hasSuffix(",") || words[index].hasSuffix(";"))
            else { return words[index] }
            // The abbreviation's own full stop goes; other punctuation stays.
            return spoken + words[index].drop { $0 != "," && $0 != ";" }
        }.joined(separator: " ")
    }

    private static func spoken(_ word: String, at index: Int, in words: [String], endsClause: Bool) -> String? {
        for (short, long) in routes where word.hasPrefix(short) && word.dropFirst(short.count).first?.isNumber == true {
            return long + word.dropFirst(short.count)
        }
        let next = endsClause || index + 1 >= words.count ? nil : words[index + 1]
        /// Another word of the same name follows, not its end or "toward".
        let nameGoesOn = next.map { $0.first?.isUppercase == true && directions[$0] == nil } ?? false
        let nameHasBegun = index > 0 && !["onto", "on", "toward", "towards", "to", "at"].contains(words[index - 1].lowercased())
        if let direction = directions[word] {
            // "Avenue E" and "E St" are lettered streets.
            if nameHasBegun, ["avenue", "ave", "street", "st"].contains(words[index - 1].lowercased()), index == 1 { return nil }
            if let next, !nameHasBegun, kinds[next] != nil, index + 2 >= words.count || !(words[index + 2].first?.isUppercase ?? false) { return nil }
            return direction
        }
        if word == "St", nameGoesOn, !nameHasBegun || directions[words[index - 1]] != nil { return "Saint" }
        if word == "Dr", nameGoesOn, !nameHasBegun || directions[words[index - 1]] != nil { return "Doctor" }
        return kinds[word]
    }
}
