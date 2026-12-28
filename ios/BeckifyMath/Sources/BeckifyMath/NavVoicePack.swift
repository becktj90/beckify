import Foundation

/// A pre-rendered navigation voice: one folder with a `pack.json` and its
/// audio. The app finds packs by folder, so a new voice is new data only.
public struct NavVoicePack: Codable, Equatable, Sendable, Identifiable {
    public struct Line: Codable, Equatable, Sendable {
        public var file: String
        public var text: String
        /// How long it runs, for lines that must finish before a direction.
        public var seconds: Double?

        public init(file: String, text: String, seconds: Double? = nil) {
            self.file = file
            self.text = text
            self.seconds = seconds
        }
    }

    public static let supportedFormat = 1

    public var formatVersion: Int
    public var id: String
    /// What the setting shows.
    public var name: String
    /// Language of the recordings, and of the directions they can stand in for.
    public var language: String
    /// Audio file for each phrase, keyed by the phrase in lowercase without
    /// punctuation ("turn slightly left").
    public var fragments: [String: String]
    /// Whole lines for a moment ("departure", "offRoute"); alternates rotate.
    public var lines: [String: [Line]]
    /// False speaks only the maneuver, leaving street names to the screen.
    public var speaksStreetNames: Bool?

    public init(
        formatVersion: Int = supportedFormat, id: String, name: String, language: String,
        fragments: [String: String], lines: [String: [Line]], speaksStreetNames: Bool? = nil
    ) {
        self.formatVersion = formatVersion
        self.id = id
        self.name = name
        self.language = language
        self.fragments = fragments
        self.lines = lines
        self.speaksStreetNames = speaksStreetNames
    }

    public var files: Set<String> {
        Set(fragments.values).union(lines.values.joined().map(\.file))
    }

    public func speaks(_ languageCode: String?) -> Bool {
        languageCode?.lowercased().hasPrefix(language.lowercased()) ?? false
    }
}

/// Part of a prompt: a recording, or text for the system voice.
public enum NavVoicePiece: Equatable, Sendable {
    case clip(String)
    case speech(String)
}

/// Distance in an advance notice.
public struct NavSpokenDistance: Equatable, Sendable {
    public var meters: Double
    public var speedUnit: DriveSpeedUnit

    public init(meters: Double, speedUnit: DriveSpeedUnit) {
        self.meters = meters
        self.speedUnit = speedUnit
    }

    private var hundredsOfFeet: Int { Int((meters / 0.3048 / 100).rounded()) * 100 }

    /// "500 feet", "0.6 miles", "400 meters", "1.0 kilometers".
    public var text: String {
        switch speedUnit {
        case .mph:
            if meters / 0.3048 >= 1_000 { return String(format: "%.1f miles", meters / 1_609.344) }
            return "\(hundredsOfFeet) feet"
        case .kmh:
            if meters >= 1_000 { return String(format: "%.1f kilometers", meters / 1_000) }
            return "\(Int(meters)) meters"
        }
    }

    /// Phrase keys that say this distance, or nil when no phrase is close
    /// enough. Miles come in the few fractions people say aloud.
    var phrases: [String]? {
        let number: Int
        let unit: String
        switch speedUnit {
        case .mph:
            if meters / 0.3048 >= 1_000 {
                let miles = meters / 1_609.344
                switch miles {
                case 0.22..<0.28: return ["in a quarter mile"]
                case 0.47..<0.53: return ["in half a mile"]
                case 0.58..<0.65: return ["in six tenths of a mile"]
                case 0.95..<1.05: return ["in one mile"]
                default: break
                }
                guard miles >= 1.95, abs(miles - miles.rounded()) < 0.05 else { return nil }
                (number, unit) = (Int(miles.rounded()), "miles")
            } else {
                (number, unit) = (hundredsOfFeet, "feet")
            }
        case .kmh:
            if meters >= 950 {
                let km = (meters / 1_000).rounded()
                guard abs(meters / 1_000 - km) < 0.05 else { return nil }
                if km == 1 { return ["in one kilometer"] }
                (number, unit) = (Int(km), "kilometers")
            } else {
                (number, unit) = (Int(meters), "meters")
            }
        }
        guard number > 0, let words = NavVoicePlanner.numberPhrases(number) else { return nil }
        return ["in"] + words + [unit]
    }
}

/// Something guidance has to say.
public enum NavAnnouncement: Equatable, Sendable {
    /// The route's first instruction, spoken after the line when it is a heading.
    case departure(instruction: String?)
    case offRoute
    /// Off the route several times on one trip.
    case offRouteAgain
    /// The last step's instruction may say which side the destination is on.
    /// `signOff` picks the voice's closing line from the pack.
    case arrival(instruction: String?, signOff: String = "arrival")
    /// No distance means the turn is now: the maneuver alone, no street name.
    case maneuver(instruction: String, distance: NavSpokenDistance?)
    case air(CabinAirSuggestion.Kind, tunnelAhead: Bool)
}

/// Turns a prompt into recordings, plus the system voice for names.
///
/// Returns nil unless every word of the prompt is accounted for. The caller
/// then speaks the whole prompt with the system voice, so nothing goes unsaid.
public enum NavVoicePlanner {
    /// - Parameter variation: counts up to rotate a line's alternates.
    public static func pieces(for announcement: NavAnnouncement, pack: NavVoicePack, variation: Int = 0) -> [NavVoicePiece]? {
        switch announcement {
        case .departure(let instruction):
            guard let line = line("departure", pack, variation) else { return nil }
            guard let found = instruction.flatMap({ maneuver(in: $0) }),
                  found.phrases.first?.hasPrefix("head ") == true,
                  let heading = clips(found.phrases, pack) else { return line }
            return line + heading + (found.rest.isEmpty || pack.speaksStreetNames == false ? [] : [.speech(found.rest)])
        case .offRoute, .offRouteAgain:
            return lineKey(for: announcement, pack: pack).flatMap { line($0, pack, variation) }
        case .arrival(let instruction, _):
            let side = instruction
                .flatMap { maneuver(in: $0) }
                .flatMap { $0.phrases.first?.hasPrefix("your destination") == true ? clips($0.phrases, pack) : nil } ?? []
            // The fact first, then the voice's own sign-off.
            guard let fact = side.isEmpty ? clips(["you have arrived"], pack) : side else { return nil }
            return fact + (lineKey(for: announcement, pack: pack).flatMap { line($0, pack, variation) } ?? [])
        case .air(let kind, let tunnelAhead):
            switch kind {
            case .outdoorAir: return line("airBad", pack, variation)
            case .freshAir:
                // The recorded line marks the moment, but it does not tell
                // the driver to switch back to fresh air, which is the
                // advice itself (and the advisor stops counting
                // recirculation time once it is given). Ray first, then
                // the instruction in the system voice.
                return line("airClear", pack, variation).map {
                    $0 + [.speech("If recirculating, switch to fresh air.")]
                }
            case .pollen: return line("pollen", pack, variation)
            case .tunnel: return tunnelAhead ? line("tunnel", pack, variation) : nil
            // These carry advice the recorded lines don't.
            case .smoke, .traffic, .longRecirculation, .fogRisk, .hotCabin: return nil
            }
        case .maneuver(let instruction, let distance):
            guard var found = maneuver(in: instruction) else { return nil }
            if pack.speaksStreetNames == false, found.exitDesignator != nil {
                // "42B" is not recorded, and "exit 42" could mean 42A.
                found = Maneuver(phrases: ["take the exit"], rest: found.rest)
            }
            guard let turn = clips(found.phrases, pack) else { return nil }
            var pieces = turn
            if let designator = found.exitDesignator { pieces.append(.speech(designator)) }
            if let distance {
                guard let lead = distance.phrases.flatMap({ prefix(for: $0, pack) }) else { return nil }
                pieces = lead + pieces
            }
            guard !found.rest.isEmpty else { return pieces }
            if distance == nil || pack.speaksStreetNames == false {
                return onlyNamesTheRoad(found.rest) ? pieces : nil
            }
            if found.rest.lowercased().hasPrefix("onto "), let onto = pack.fragments["onto"] {
                return pieces + [.clip(onto), .speech(String(found.rest.dropFirst(5)))]
            }
            return pieces + [.speech(found.rest)]
        }
    }

    /// The line an announcement uses, so the caller can count its alternates.
    public static func lineKey(for announcement: NavAnnouncement, pack: NavVoicePack) -> String? {
        func available(_ key: String, or usual: String) -> String { pack.lines[key]?.isEmpty == false ? key : usual }
        switch announcement {
        case .departure: return "departure"
        case .offRoute: return "offRoute"
        case .offRouteAgain: return available("offRouteAgain", or: "offRoute")
        case .arrival(_, let signOff): return available(signOff, or: "arrival")
        case .maneuver: return nil
        case .air(let kind, _):
            switch kind {
            case .outdoorAir: return "airBad"
            case .freshAir: return "airClear"
            case .pollen: return "pollen"
            case .tunnel: return "tunnel"
            case .smoke, .traffic, .longRecirculation, .fogRisk, .hotCabin: return nil
            }
        }
    }

    private static func line(_ name: String, _ pack: NavVoicePack, _ variation: Int) -> [NavVoicePiece]? {
        guard let options = pack.lines[name], !options.isEmpty else { return nil }
        return [.clip(options[abs(variation % options.count)].file)]
    }

    private static func clips(_ phrases: [String], _ pack: NavVoicePack) -> [NavVoicePiece]? {
        let files = phrases.compactMap { pack.fragments[$0] }
        return files.count == phrases.count ? files.map(NavVoicePiece.clip) : nil
    }

    /// Prefers one recording of the whole distance over joined words.
    private static func prefix(for phrases: [String], _ pack: NavVoicePack) -> [NavVoicePiece]? {
        clips([phrases.joined(separator: " ")], pack) ?? clips(phrases, pack)
    }

    static func numberPhrases(_ number: Int) -> [String]? {
        let small = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                     "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty"]
        let tens = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
        switch number {
        case 0...20: return [small[number]]
        case 21...99: return [tens[number / 10]] + (number % 10 == 0 ? [] : [small[number % 10]])
        case 100...999:
            let rest = number % 100 == 0 ? [] : numberPhrases(number % 100) ?? []
            return ["\(small[number / 100]) hundred"] + rest
        case 1_000: return ["one thousand"]
        default: return nil
        }
    }

    // MARK: Reading MapKit's instruction

    struct Maneuver: Equatable {
        var phrases: [String]
        /// "42B": an exit the recordings cannot count to.
        var exitDesignator: String?
        /// What follows the maneuver, usually "onto Main St".
        var rest: String
    }

    /// Wordings mapped to recorded phrases, longest first so "turn left"
    /// cannot claim "turn left" out of a longer match.
    private static let wordings: [(wording: String, phrase: String)] = {
        var all: [(String, String)] = [
            ("continue straight", "continue straight"), ("go straight", "continue straight"),
            ("merge", "merge"), ("take the exit", "take the exit"),
            ("make a u-turn", "make a u turn"), ("make a u turn", "make a u turn"),
            ("you have arrived", "you have arrived"),
        ]
        for side in ["left", "right"] {
            all += ["turn slightly", "make a slight", "slight", "bear"].map { ("\($0) \(side)", "turn slightly \(side)") }
            all += ["make a sharp", "turn sharp", "turn sharply", "sharp"].map { ("\($0) \(side)", "make a sharp \(side)") }
            all += ["turn", "make a", "take a"].map { ("\($0) \(side)", "turn \(side)") }
            all += [("keep \(side)", "keep \(side)"), ("keep to the \(side)", "keep \(side)")]
            for your in ["your destination is on", "the destination is on"] {
                all += ["the", "your"].map { ("\(your) \($0) \(side)", "your destination is on the \(side)") }
            }
        }
        for heading in ["north", "south", "east", "west", "northeast", "northwest", "southeast", "southwest"] {
            all.append(("head \(heading)", "head \(heading)"))
        }
        for (word, ordinal) in [("first", "1st"), ("second", "2nd"), ("third", "3rd"), ("fourth", "4th")] {
            for number in [word, ordinal] {
                for lead in ["at the roundabout, take", "at the roundabout take"] {
                    all.append(("\(lead) the \(number) exit", "at the roundabout take the \(word) exit"))
                }
            }
        }
        return all.sorted { $0.0.count > $1.0.count }
    }()

    static func maneuver(in instruction: String) -> Maneuver? {
        let text = instruction
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        let lower = text.lowercased()
        // Lowercasing can change a string's length in some scripts; offsets
        // below assume it didn't.
        guard lower.count == text.count else { return nil }

        func rest(after count: Int) -> String? {
            let tail = text.dropFirst(count)
            guard let next = tail.first else { return "" }
            guard next == " " || next == "," else { return nil }
            return tail.trimmingCharacters(in: CharacterSet(charactersIn: ", "))
        }

        if lower.hasPrefix("take exit ") {
            let words = text.dropFirst("take exit ".count).split(separator: " ", maxSplits: 1).map(String.init)
            guard let exit = words.first?.trimmingCharacters(in: CharacterSet(charactersIn: ",")),
                  exit.first?.isNumber == true else { return nil }
            let tail = words.count > 1 ? words[1] : ""
            if exit.allSatisfy({ ("0"..."9").contains($0) }), let number = Int(exit), let spoken = numberPhrases(number) {
                return Maneuver(phrases: ["take exit"] + spoken, rest: tail)
            }
            return Maneuver(phrases: ["take exit"], exitDesignator: exit, rest: tail)
        }
        // The road changes its name; nothing turns.
        if lower.hasPrefix("continue onto ") || lower.hasPrefix("continue on ") {
            return Maneuver(phrases: ["continue straight"], rest: String(text.dropFirst("continue ".count)))
        }
        for (wording, phrase) in wordings where lower.hasPrefix(wording) {
            if let rest = rest(after: wording.count) { return Maneuver(phrases: [phrase], rest: rest) }
        }
        return nil
    }

    /// True when dropping `rest` loses a name and not a second instruction.
    private static func onlyNamesTheRoad(_ rest: String) -> Bool {
        let words = rest.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        guard let first = words.first, ["onto", "on", "toward", "towards", "to", "at", "for"].contains(first) else { return false }
        return !words.contains("then") && !["turn", "keep", "merge", "exit"].contains(where: words.contains)
    }
}
