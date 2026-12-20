import Foundation

/// Conversation Mode and device linking. Two people, two languages, one translator each.
///
/// Each person picks a character who speaks *their own* language, so they hear the
/// other person's words in a familiar voice: Spanish listeners get Tito, Lupita or Humberto,
/// French listeners get Mathieu or Steve, English listeners get Bodie, Junie, Pearl, Sloane
/// and the rest. Pure logic only, so it runs under `swift test` on Linux.
///
/// Three languages means the translation direction depends on *both* people: use
/// `direction(from:to:)` / `route(from:to:)`, never a one-language lookup.
public enum CrewTalkConversationLanguage: String, CaseIterable, Codable, Sendable {
    case english = "en"
    case spanish = "es"
    /// Canadian French (Québécois / Montréal).
    case french = "fr"

    /// Label shown on the person's side of the screen.
    public var label: String {
        switch self {
        case .english: return "English"
        case .spanish: return "Español"
        case .french: return "Français"
        }
    }

    /// Direction used for *this person's own speech*: the Speech locale and the
    /// "nothing to translate" / "speech unavailable" messages. It depends only on the
    /// language being spoken (English reuses `.englishToSpanish`; its source is English).
    /// Never use it to pick the translate request; that needs the listener too.
    public var speechDirection: SpanishTranslateDirection {
        switch self {
        case .english: return .englishToSpanish
        case .spanish: return .spanishToEnglish
        case .french: return .frenchToEnglish
        }
    }

    /// The single `/api/translate` direction when this person speaks and `listener` hears,
    /// or nil when there is no direct server route: same language, or Spanish <-> French.
    /// Use `route(to:)` to get the two-hop path for Spanish <-> French.
    public func direction(to listener: CrewTalkConversationLanguage) -> SpanishTranslateDirection? {
        switch (self, listener) {
        case (.english, .spanish): return .englishToSpanish
        case (.spanish, .english): return .spanishToEnglish
        case (.english, .french): return .englishToFrench
        case (.french, .english): return .frenchToEnglish
        default: return nil
        }
    }

    /// Pair-aware direction: `CrewTalkConversationLanguage.direction(from:to:)`.
    public static func direction(
        from speaker: CrewTalkConversationLanguage,
        to listener: CrewTalkConversationLanguage
    ) -> SpanishTranslateDirection? {
        speaker.direction(to: listener)
    }

    /// The translate calls needed to carry this person's words to `listener`.
    /// One call when English is on either end; two calls through English for Spanish <-> French
    /// (the server has no direct es <-> fr direction). Nil when both speak the same language.
    public func route(to listener: CrewTalkConversationLanguage) -> CrewTalkTranslationRoute? {
        guard self != listener else { return nil }
        if let direct = direction(to: listener) { return CrewTalkTranslationRoute(steps: [direct]) }
        guard let toEnglish = direction(to: .english), let fromEnglish = CrewTalkConversationLanguage.english.direction(to: listener) else {
            return nil
        }
        return CrewTalkTranslationRoute(steps: [toEnglish, fromEnglish])
    }

    public static func route(
        from speaker: CrewTalkConversationLanguage,
        to listener: CrewTalkConversationLanguage
    ) -> CrewTalkTranslationRoute? {
        speaker.route(to: listener)
    }

    /// Characters who speak this language, for the person who *listens* in it.
    public var roster: [CrewTalkMember] {
        CrewTalkMember.roster(for: listenerRosterDirection)
    }

    public var defaultCrew: CrewTalkMember {
        CrewTalkMember.defaultMember(for: listenerRosterDirection)
    }

    /// The direction whose output language is this one (a person hears in their own language).
    private var listenerRosterDirection: SpanishTranslateDirection {
        switch self {
        case .english: return .spanishToEnglish
        case .spanish: return .englishToSpanish
        case .french: return .englishToFrench
        }
    }

    /// `en`, `en-US`, `es_MX`, `fr-CA`, and so on. Anything else is nil.
    public static func parse(_ raw: String?) -> CrewTalkConversationLanguage? {
        let folded = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        let primary = folded.split(separator: "-").first.map(String.init) ?? ""
        return CrewTalkConversationLanguage(rawValue: primary)
    }

    /// The character must speak this language. Anything else snaps to the default.
    public func resolvedCrew(_ crew: CrewTalkMember?) -> CrewTalkMember {
        if let crew, roster.contains(crew) { return crew }
        return defaultCrew
    }
}

/// The `/api/translate` calls that carry one person's words to the other. `steps` run in order;
/// each step's output is the next step's input. Two steps always pivot through English.
public struct CrewTalkTranslationRoute: Equatable, Sendable {
    public var steps: [SpanishTranslateDirection]

    public init(steps: [SpanishTranslateDirection]) {
        self.steps = steps
    }

    public var isViaEnglish: Bool { steps.count > 1 }
}

/// What the listener sees and hears for one translated line.
public struct CrewTalkConversationLines: Equatable, Sendable {
    /// On-screen text, without laugh tags.
    public var display: String
    /// The string sent to `/api/speak`. Clamped to the speak limit.
    public var speak: String

    public init(display: String, speak: String) {
        self.display = display
        self.speak = speak
    }
}

public enum CrewTalkConversation {
    /// Build the listener's line from the speaker's words and the API translation.
    /// The listener's character does the dialect rewrite, exactly as on the main Crew Talk screen.
    ///
    /// `translation` is already in the listener's language. For Spanish <-> French the translation
    /// went through English; pass that middle English as `englishPivot` so the listener's character
    /// can still rewrite from English (Tito's templates, Mathieu / Steve have none).
    public static func lines(
        sourceText: String,
        translation: String,
        englishPivot: String? = nil,
        from speakerLanguage: CrewTalkConversationLanguage,
        to listenerLanguage: CrewTalkConversationLanguage,
        listenerCrew: CrewTalkMember
    ) -> CrewTalkConversationLines {
        let source = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let translated = translation.trimmingCharacters(in: .whitespacesAndNewlines)
        let crew = listenerLanguage.resolvedCrew(listenerCrew)

        let direction: SpanishTranslateDirection
        let english: String
        let other: String
        switch listenerLanguage {
        case .english:
            // The helpers' "spanish" slot is the non-English line, whichever language it is.
            direction = speakerLanguage == .french ? .frenchToEnglish : .spanishToEnglish
            english = translated
            other = source
        case .spanish, .french:
            direction = listenerLanguage == .french ? .englishToFrench : .englishToSpanish
            if speakerLanguage == .english {
                english = source
            } else {
                english = (englishPivot ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            }
            other = translated
        }

        let shown = SpanishTranslatorAPI.spokenAnswerForDock(
            crew: crew,
            direction: direction,
            english: english,
            spanish: other,
            fallback: translated
        )
        let spoken = SpanishTranslatorAPI.lineToSpeak(
            crew: crew,
            direction: direction,
            english: english,
            spanish: other,
            fallback: translated
        )
        let display = SpanishTranslatorAPI.displayText(shown)
        let speakLine = spoken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? translated : spoken
        return CrewTalkConversationLines(
            display: display.isEmpty ? SpanishTranslatorAPI.displayText(translated) : display,
            speak: SpanishTranslatorAPI.clampSpeakText(speakLine)
        )
    }
}

/// One side of the conversation.
public struct CrewTalkSeat: Equatable, Sendable {
    public var language: CrewTalkConversationLanguage
    public var crew: CrewTalkMember

    public init(language: CrewTalkConversationLanguage, crew: CrewTalkMember? = nil) {
        self.language = language
        self.crew = language.resolvedCrew(crew)
    }
}

/// Two people sharing one phone. Each seat picks its own language; the two seats never share one.
/// By default seat 0 speaks English and seat 1 speaks Spanish.
/// The listener's character voices each line, then the turn passes.
public struct CrewTalkLocalConversation: Equatable, Sendable {
    public private(set) var seats: [CrewTalkSeat]
    public private(set) var speakerIndex: Int

    public init(englishCrew: CrewTalkMember? = nil, spanishCrew: CrewTalkMember? = nil) {
        self.seats = [
            CrewTalkSeat(language: .english, crew: englishCrew),
            CrewTalkSeat(language: .spanish, crew: spanishCrew),
        ]
        self.speakerIndex = 0
    }

    /// Explicit seats. If both ask for the same language, seat 1 moves to the first other language.
    public init(first: CrewTalkSeat, second: CrewTalkSeat) {
        var second = second
        if second.language == first.language {
            let alternative = CrewTalkConversationLanguage.allCases.first { $0 != first.language } ?? .spanish
            second = CrewTalkSeat(language: alternative, crew: nil)
        }
        self.seats = [first, second]
        self.speakerIndex = 0
    }

    public var speaker: CrewTalkSeat { seats[speakerIndex] }
    public var listener: CrewTalkSeat { seats[1 - speakerIndex] }

    /// The same two seats with the turn back on seat 0.
    public var restarted: CrewTalkLocalConversation {
        CrewTalkLocalConversation(first: seats[0], second: seats[1])
    }

    /// Returns false when the character does not speak that seat's language.
    @discardableResult
    public mutating func setCrew(_ crew: CrewTalkMember, forSeat index: Int) -> Bool {
        guard seats.indices.contains(index), seats[index].language.roster.contains(crew) else {
            return false
        }
        seats[index].crew = crew
        return true
    }

    /// Give a seat a language. If the other seat already has it, the other seat takes this seat's
    /// old language (a swap), so the seats never share a language. Characters that do not speak
    /// the new language snap to that language's default. Returns false for a bad seat index.
    @discardableResult
    public mutating func setLanguage(_ language: CrewTalkConversationLanguage, forSeat index: Int) -> Bool {
        guard seats.indices.contains(index) else { return false }
        let previous = seats[index].language
        guard previous != language else { return true }
        let otherIndex = 1 - index
        if seats[otherIndex].language == language {
            seats[otherIndex] = CrewTalkSeat(language: previous, crew: seats[otherIndex].crew)
        }
        seats[index] = CrewTalkSeat(language: language, crew: seats[index].crew)
        return true
    }

    public mutating func passTurn() {
        speakerIndex = 1 - speakerIndex
    }

    public mutating func giveTurn(to index: Int) {
        guard seats.indices.contains(index) else { return }
        speakerIndex = index
    }
}

/// Short pairing codes. The alphabet drops 0/O and 1/I so a code is easy to read aloud.
public enum CrewTalkRoomCode {
    public static let length = 6

    public static func normalize(_ raw: String) -> String {
        String(raw.uppercased().filter { $0.isLetter || $0.isNumber })
    }

    public static func isComplete(_ raw: String) -> Bool {
        normalize(raw).count == length
    }
}

/// Events from `GET /api/rooms/:code/events`. One JSON object per `data:` line.
public enum CrewTalkRoomEvent: Equatable, Sendable {
    case ready(partnerLanguage: CrewTalkConversationLanguage?, partnerOnline: Bool)
    case peer(language: CrewTalkConversationLanguage, online: Bool)
    case message(id: String, language: CrewTalkConversationLanguage, text: String)
    case closed

    /// Returns nil for comments (`: ping`), blank lines, and anything malformed.
    public static func parse(sseLine: String) -> CrewTalkRoomEvent? {
        let line = sseLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard line.hasPrefix("data:") else { return nil }
        let json = line.dropFirst("data:".count).trimmingCharacters(in: .whitespaces)
        guard let data = json.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let kind = object["t"] as? String else {
            return nil
        }
        let language = CrewTalkConversationLanguage.parse(object["language"] as? String)
        switch kind {
        case "ready":
            let partner = CrewTalkConversationLanguage.parse(object["partnerLanguage"] as? String)
            return .ready(partnerLanguage: partner, partnerOnline: (object["partnerOnline"] as? Bool) ?? false)
        case "peer":
            guard let language else { return nil }
            return .peer(language: language, online: (object["online"] as? Bool) ?? false)
        case "message":
            guard let language,
                  let id = object["id"] as? String,
                  let text = object["text"] as? String,
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            return .message(id: id, language: language, text: text)
        case "closed":
            return .closed
        default:
            return nil
        }
    }
}

/// JSON bodies for the room routes.
public enum CrewTalkRoomAPI {
    public static let roomsPath = "/api/rooms"

    public static func path(code: String, action: String) -> String {
        "\(roomsPath)/\(CrewTalkRoomCode.normalize(code))/\(action)"
    }

    public static func languageBody(_ language: CrewTalkConversationLanguage) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["language": language.rawValue], options: [.sortedKeys])
    }

    public static func messageBody(pid: String, text: String) throws -> Data {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return try JSONSerialization.data(
            withJSONObject: ["pid": pid, "text": SpanishTranslatorAPI.clampSpeakText(trimmed)],
            options: [.sortedKeys]
        )
    }

    public static func leaveBody(pid: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["pid": pid], options: [.sortedKeys])
    }
}
