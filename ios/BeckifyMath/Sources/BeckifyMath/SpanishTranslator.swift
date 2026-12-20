import Foundation

/// Who Crew Talk is speaking as. Portrait stays on screen. Speech uses that ElevenLabs voice.
public enum CrewTalkMember: String, CaseIterable, Codable, Sendable {
    case bodieHale
    case titoSolano
    case lupitaReyes
    /// Humberto Arismendi, English -> Spanish: polished Caracas Venezuelan Spanish.
    case humbertoArismendi
    /// The same Humberto for Spanish -> English: full meaning in courteous English with a
    /// thick Venezuelan accent. Separate case so each roster keeps one speak language.
    case humbertoArismendiEnglish
    case juniePell
    case pearl
    /// ElevenLabs seed Cos locked for this voice: 50505. Speak client does not POST seed yet (route has no seed field).
    case sloaneMerritt
    /// Dre Lacey: Spanish -> English in heavy, profane East Oakland / Bay Area slang.
    case dreLacey
    /// Vernon Crandall: Spanish/French -> English in rural Granville, NY (Slate Valley): vulgar yet erudite.
    case vernonCrandall
    /// Rene Boudreaux: Spanish/French -> English in New Orleans, LA (Ninth Ward & Westbank): highly vulgar with authentic NOLA dialect.
    case reneBoudreaux
    /// Darlene Guidry: Spanish/French -> English in New Orleans, LA (St. Claude & Bywater): raspy, chain-smoking, cackling degenerate with a thick Yat accent.
    case darleneGuidry
    /// Gen Z helper (Kaylee): Spanish -> English in upbeat, casual, heavily current English.
    case genZ
    /// Millennial helper (Tyler): Spanish -> English in friendly, slightly ironic 2010s phrasing.
    case millennial
    /// Gen X helper (Gary): Spanish -> English in dry, sarcastic, understated 80s/90s phrasing.
    case genX
    /// Gen Alpha helper (Jaxon): Spanish -> English in bright, heavily current kid-internet slang.
    case genAlpha
    /// Mathieu Tremblay, English -> French: the professional Montréal electrician. Polite, clean Québécois.
    case mathieuTremblay
    /// Steve Gagnon, English -> French: the vulgar Montréal electrician. Raw joual with sacres.
    case steveGagnon

    public static let storageKey = "crewTalk.member"
    /// Playback model sent to `/api/speak`. The key stays on the server.
    public static let speakModel = "eleven_v3"
    /// ElevenLabs `/api/speak` settings for Junie only. Thick, slow, barely-straight delivery.
    /// The key stays on the server. Voice id stays `m2X69O7Xomk9219qo0Gy`.
    public static let junieSpeakStability = 0.15
    public static let junieSpeakSimilarity = 0.72
    public static let junieSpeakStyle = 1.0
    public static let junieSpeakSpeed = 0.64

    public var displayName: String {
        switch self {
        case .bodieHale: return "Bodie Hale"
        case .titoSolano: return "Tito Solano"
        case .lupitaReyes: return "Lupita Reyes"
        case .humbertoArismendi, .humbertoArismendiEnglish: return "Humberto Arismendi"
        case .juniePell: return "Junie Pell"
        case .pearl: return "Pearl"
        case .sloaneMerritt: return "Sloane Merritt"
        case .dreLacey: return "Dre Lacey"
        case .vernonCrandall: return "Vernon Crandall"
        case .reneBoudreaux: return "Rene Boudreaux"
        case .darleneGuidry: return "Darlene Guidry"
        case .genZ: return "Kaylee (Gen Z)"
        case .millennial: return "Tyler (Millennial)"
        case .genX: return "Gary (Gen X)"
        case .genAlpha: return "Jaxon (Gen Alpha)"
        case .mathieuTremblay: return "Mathieu Tremblay"
        case .steveGagnon: return "Steve Gagnon"
        }
    }

    /// First name for 44 pt crew chips (not truncated full names).
    public var firstName: String {
        switch self {
        case .bodieHale: return "Bodie"
        case .titoSolano: return "Tito"
        case .lupitaReyes: return "Lupita"
        case .humbertoArismendi, .humbertoArismendiEnglish: return "Humberto"
        case .juniePell: return "Junie"
        case .pearl: return "Pearl"
        case .sloaneMerritt: return "Sloane"
        case .dreLacey: return "Dre"
        case .vernonCrandall: return "Vernon"
        case .reneBoudreaux: return "Rene"
        case .darleneGuidry: return "Darlene"
        // The generation is the visible label on the chips and under the sprite.
        case .genZ: return "Kaylee"
        case .millennial: return "Tyler"
        case .genX: return "Gary"
        case .genAlpha: return "Jaxon"
        case .mathieuTremblay: return "Mathieu"
        case .steveGagnon: return "Steve"
        }
    }

    /// ElevenLabs voice id. Case-sensitive. Not an OpenAI voice name.
    public var voiceID: String {
        switch self {
        case .bodieHale: return "XVO6RhOYU9ZEKHFXrx6b"
        case .titoSolano: return "goyf4sY4AqSvMIeO1hb5"
        case .lupitaReyes: return "iGXRQ0smdhSFlb6iV1Pr"
        case .humbertoArismendi, .humbertoArismendiEnglish: return "IvXILleF0UhlyqiuUo87"
        case .juniePell: return "m2X69O7Xomk9219qo0Gy"
        case .pearl: return "xDnrPZyqSbomyfOcnNpu"
        case .sloaneMerritt: return "qMmZtYs7EKOOIm0u211n"
        case .dreLacey: return "MAPMuGNkK84YjEK5kMBn"
        // ElevenLabs premade "Bill - Wise, Mature, Balanced" (verified American male).
        case .vernonCrandall: return "pqHfZKP75CvOlQylNhV4"
        // ElevenLabs professional voice "Drag Jackson" (deep raspy Southern male).
        case .reneBoudreaux: return "SHiZvifpX6NOyojATxRy"
        // ElevenLabs Voice Library "Jarin - Sarcastic and Raspy" (raspy middle-aged American female).
        case .darleneGuidry: return "gKryUNZzRDpaLbPZPsQp"
        // ElevenLabs premade voices: Jessica, Will, Roger.
        case .genZ: return "cgSgspJ2msm6clMCkdW9"
        case .millennial: return "bIHbv24MWmeRgasZH58o"
        case .genX: return "CwhRBWXzGAHq8TQ4Fs17"
        case .genAlpha: return "TX3LPaxmHKxFdv7VOQHJ"
        // ElevenLabs "David - Deep Audiobook & Documentary" (verified fr-quebec accent).
        case .mathieuTremblay: return "cCYjmrGZaI86GUJ7F2Nn"
        // ElevenLabs "Russ - Deep, Smooth and Articulate" (verified fr-quebec accent).
        case .steveGagnon: return "HKFOb9iktHA85uKXydRT"
        }
    }

    /// Idle 16-bit sprite. Shown whenever audio is not playing.
    public var portraitAssetName: String {
        switch self {
        case .bodieHale: return "crewBodieHale"
        case .titoSolano: return "crewTitoSolano"
        case .lupitaReyes: return "crewLupitaReyes"
        case .humbertoArismendi, .humbertoArismendiEnglish: return "crewHumbertoArismendi"
        case .juniePell: return "crewJuniePell"
        case .pearl: return "crewPearl"
        case .sloaneMerritt: return "crewSloaneMerritt"
        case .dreLacey: return "crewDreLacey"
        case .vernonCrandall: return "crewVernonCrandall"
        case .reneBoudreaux: return "crewReneBoudreaux"
        case .darleneGuidry: return "crewDarleneGuidry"
        case .genZ: return "crewGenZ"
        case .millennial: return "crewMillennial"
        case .genX: return "crewGenX"
        case .genAlpha: return "crewGenAlpha"
        case .mathieuTremblay: return "crewMathieuTremblay"
        case .steveGagnon: return "crewSteveGagnon"
        }
    }

    /// Talk frame. Swapped with the idle sprite while audio plays.
    public var talkAssetName: String {
        switch self {
        case .bodieHale: return "crewBodieHaleTalk"
        case .titoSolano: return "crewTitoSolanoTalk"
        case .lupitaReyes: return "crewLupitaReyesTalk"
        case .humbertoArismendi, .humbertoArismendiEnglish: return "crewHumbertoArismendiTalk"
        case .juniePell: return "crewJuniePellTalk"
        case .pearl: return "crewPearlTalk"
        case .sloaneMerritt: return "crewSloaneMerrittTalk"
        case .dreLacey: return "crewDreLaceyTalk"
        case .vernonCrandall: return "crewVernonCrandallTalk"
        case .reneBoudreaux: return "crewReneBoudreauxTalk"
        case .darleneGuidry: return "crewDarleneGuidryTalk"
        case .genZ: return "crewGenZTalk"
        case .millennial: return "crewMillennialTalk"
        case .genX: return "crewGenXTalk"
        case .genAlpha: return "crewGenAlphaTalk"
        case .mathieuTremblay: return "crewMathieuTremblayTalk"
        case .steveGagnon: return "crewSteveGagnonTalk"
        }
    }

    public var blurb: String {
        switch self {
        case .bodieHale: return "Laid-back California stoner buddy. Slow, raspy, and always laughing."
        case .titoSolano: return "Cuban jobsite Spanish. Raspy, direct, and steady."
        case .lupitaReyes: return "Mexican Spanish, Jalisco and Mexico City. Warm diminutives, light asides."
        case .humbertoArismendi: return "Caracas Venezuelan Spanish. Seasoned, courteous, and polished."
        case .humbertoArismendiEnglish: return "Courteous English with a thick Venezuelan accent. Seasoned and polished."
        case .juniePell: return "Ornery backwoods moonshiner from swamp country. Thick, proud, and funny."
        case .pearl: return "Warm English. Softens a blunt ask and still makes it."
        case .sloaneMerritt: return "A polished HR lead who turns a blunt ask into a meeting."
        case .dreLacey: return "East Oakland Bay slang. Loud, profane, and hella funny."
        case .vernonCrandall: return "Rural Granville, NY (Slate Valley). Vulgar yet razor-sharp, erudite, and wildly articulate."
        case .reneBoudreaux: return "New Orleans, LA (Ninth Ward & Westbank). Highly vulgar with authentic NOLA dialect."
        case .darleneGuidry: return "New Orleans, LA (St. Claude & Bywater). Raspy, chain-smoking, cackling degenerate with a thick Yat accent."
        case .genZ: return "Gen Z (Kaylee). Upbeat and casual, with current slang turned up."
        case .millennial: return "Millennial (Tyler). Friendly and a little ironic, in 2010s internet phrasing, turned up."
        case .genX: return "Gen X (Gary). Dry, sarcastic, and unbothered, in 80s and 90s phrasing, turned up."
        case .genAlpha: return "Gen Alpha (Jaxon). Bright and earnest, in current kid internet slang, turned up."
        case .mathieuTremblay: return "Montréal French, professional. Polite, polished, and respectful, in clean Québécois."
        case .steveGagnon: return "Montréal French, vulgar. Loud, blunt, and unfiltered joual, with sacres."
        }
    }

    /// Language this person speaks. Tito is Spanish; Mathieu is French; Bodie and Junie are English.
    public var speakLanguage: String {
        switch self {
        case .mathieuTremblay, .steveGagnon: return "fr"
        case .titoSolano, .lupitaReyes, .humbertoArismendi: return "es"
        case .bodieHale, .juniePell, .pearl, .sloaneMerritt, .humbertoArismendiEnglish, .dreLacey, .vernonCrandall, .reneBoudreaux, .darleneGuidry, .genZ, .millennial, .genX, .genAlpha: return "en"
        }
    }

    /// True for the people who speak the translated language (Spanish or French), never English.
    /// They are never handed raw typed English to speak.
    public var speaksTranslatedLanguage: Bool { speakLanguage != "en" }

    /// Shipped crew are on a direction roster. A hidden voice would be false.
    public var isReleased: Bool {
        switch self {
        case .bodieHale, .titoSolano, .lupitaReyes, .humbertoArismendi, .humbertoArismendiEnglish, .juniePell, .pearl, .sloaneMerritt, .dreLacey, .vernonCrandall, .reneBoudreaux, .darleneGuidry, .genZ, .millennial, .genX, .genAlpha, .mathieuTremblay, .steveGagnon:
            return true
        }
    }

    public var prefersFemaleDeviceVoice: Bool {
        self == .lupitaReyes || self == .juniePell || self == .pearl || self == .sloaneMerritt || self == .genZ || self == .darleneGuidry
    }

    /// Apple fallback pace. Cloud voice is the real character.
    public var appleRateFactor: Float {
        switch self {
        case .bodieHale: return 0.86
        case .titoSolano: return 0.84
        case .lupitaReyes: return 0.92
        case .humbertoArismendi, .humbertoArismendiEnglish: return 0.86
        case .juniePell: return 0.70
        case .pearl: return 0.92
        case .sloaneMerritt: return 0.94
        case .dreLacey: return 0.98
        case .vernonCrandall: return 0.94
        case .reneBoudreaux: return 0.95
        case .darleneGuidry: return 0.97
        case .genZ: return 1.0
        case .millennial: return 0.96
        case .genX: return 0.88
        case .genAlpha: return 1.04
        case .mathieuTremblay: return 0.90
        case .steveGagnon: return 1.04
        }
    }

    public var applePitchMultiplier: Float {
        switch self {
        case .bodieHale: return 0.92
        case .titoSolano: return 0.86
        case .lupitaReyes: return 1.05
        case .humbertoArismendi, .humbertoArismendiEnglish: return 0.88
        case .juniePell: return 0.90
        case .pearl: return 1.0
        case .sloaneMerritt: return 1.0
        case .dreLacey: return 0.94
        case .vernonCrandall: return 0.92
        case .reneBoudreaux: return 0.91
        case .darleneGuidry: return 0.96
        case .genZ: return 1.08
        case .millennial: return 0.98
        case .genX: return 0.90
        case .genAlpha: return 1.10
        case .mathieuTremblay: return 0.94
        case .steveGagnon: return 1.06
        }
    }

    public static func parse(_ raw: String?) -> CrewTalkMember {
        let folded = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
        switch folded {
        case "bodiehale", "bodie": return .bodieHale
        case "juniepell", "junie": return .juniePell
        case "pearl": return .pearl
        case "sloanemerritt", "sloane": return .sloaneMerritt
        case "drelacey", "dre": return .dreLacey
        case "vernoncrandall", "vernon", "granville": return .vernonCrandall
        case "reneboudreaux", "rene", "boudreaux", "neworleans", "nola", "yat": return .reneBoudreaux
        case "darleneguidry", "darlene", "guidry", "stclaude", "bywater": return .darleneGuidry
        case "genz", "kaylee", "maddielowe", "maddie": return .genZ
        case "millennial", "tyler", "joshtanner", "josh": return .millennial
        case "genx", "gary", "toddkessler", "todd": return .genX
        case "genalpha", "jaxon": return .genAlpha
        case "titosolano", "tito": return .titoSolano
        case "lupitareyes", "lupita": return .lupitaReyes
        case "humbertoarismendi", "humberto": return .humbertoArismendi
        case "humbertoarismendienglish": return .humbertoArismendiEnglish
        case "mathieutremblay", "mathieu": return .mathieuTremblay
        case "stevegagnon", "steve": return .steveGagnon
        default: return .titoSolano
        }
    }
}


/// Cloud translate / speak register. UI labels stay generic (`Clean` / `Jobsite`).
public enum SpanishVoiceMode: String, CaseIterable, Codable, Sendable {
    case jobsite
    case clean

    public static let storageKey = "spanishTranslator.voiceMode"

    public var apiValue: String { rawValue }

    /// Chrome label — never "princess" / "profane".
    public var uiLabel: String {
        switch self {
        case .jobsite: return "Jobsite"
        case .clean: return "Clean"
        }
    }

    public var defaultSpeakVoice: String {
        switch self {
        case .jobsite: return "onyx"
        case .clean: return "nova"
        }
    }

    /// Neural TTS voice id for `/api/speak`. English (ES→EN) uses male `echo`
    /// (California). Spanish still follows Clean (`nova`) / Jobsite (`onyx`).
    /// Deep South playback passes `ballad` itself — see `deepSouthSpeakVoice`.
    public func defaultSpeakVoice(language: String) -> String {
        let folded = SpanishTranslatorAPI.normalizeLocaleID(language)
        if SpanishTranslatorAPI.localePrimary(folded) == "en" {
            return SpanishTranslatorAPI.californiaSpeakVoice
        }
        return defaultSpeakVoice
    }

    public var dialectHint: String {
        switch self {
        case .jobsite: return "cuban_florida_jobsite"
        case .clean: return "cuban_florida_clean"
        }
    }

    public static func parse(_ raw: String?) -> SpanishVoiceMode {
        let folded = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if folded == "clean" || folded == "polished" || folded == "a" { return .clean }
        return .jobsite
    }
}

/// Which way Spanish Translator runs. English → Spanish stays the default.
public enum SpanishTranslateDirection: String, CaseIterable, Codable, Sendable {
    /// Auto-detect: the server (or Apple on-device language ID) hears English, Spanish, or Canadian French
    /// and resolves one of the four concrete directions. Never the stored default.
    case auto
    case englishToSpanish
    case spanishToEnglish
    /// English -> Montréal French, spoken by Mathieu Tremblay (professional) or Steve Gagnon (vulgar).
    case englishToFrench
    /// Canadian French (Québécois / Montréal) -> English, spoken by the same English crew as Spanish -> English.
    case frenchToEnglish

    public static let storageKey = "spanishTranslator.direction"

    public var uiLabel: String {
        switch self {
        case .auto: return "Auto-detect"
        case .englishToSpanish: return "English → Spanish"
        case .spanishToEnglish: return "Spanish → English"
        case .englishToFrench: return "English → French"
        case .frenchToEnglish: return "French → English"
        }
    }

    /// Short label for the three-segment picker so it fits a small iPhone.
    public var compactLabel: String {
        switch self {
        case .auto: return "Auto"
        case .englishToSpanish: return "EN → ES"
        case .spanishToEnglish: return "ES → EN"
        case .englishToFrench: return "EN → FR"
        case .frenchToEnglish: return "FR → EN"
        }
    }

    /// BCP-47-ish tag sent as `sourceLanguage`.
    public var sourceLanguage: String {
        switch self {
        case .auto: return "auto"
        case .englishToSpanish, .englishToFrench: return "en"
        case .spanishToEnglish: return "es"
        case .frenchToEnglish: return "fr"
        }
    }

    /// BCP-47-ish tag sent as `targetLanguage`.
    public var targetLanguage: String {
        switch self {
        case .auto: return "auto"
        case .englishToSpanish: return "es"
        case .spanishToEnglish, .frenchToEnglish: return "en"
        case .englishToFrench: return "fr"
        }
    }

    /// `/api/speak` `language` and the Apple fallback voice family.
    public var speakLanguage: String { targetLanguage }

    /// True for Auto-detect, whose concrete direction is only known after the language is heard.
    public var isAuto: Bool { self == .auto }

    /// The concrete direction for a detected source language. Non-auto directions return themselves.
    /// English goes to `partnerLanguage`; an unknown source is treated as English.
    public func resolvedDirection(
        detectedSource: String?,
        partnerLanguage: CrewTalkPartnerLanguage = .spanish
    ) -> SpanishTranslateDirection {
        guard isAuto else { return self }
        let primary = (detectedSource ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
            .split(separator: "-").first.map(String.init) ?? ""
        switch primary {
        case "es": return .spanishToEnglish
        case "fr": return .frenchToEnglish
        default: return partnerLanguage.englishDirection
        }
    }

    /// "Detected: FR → EN" for a concrete direction; plain "Auto" for `.auto` itself.
    public var compactDetectedLabel: String {
        isAuto ? compactLabel : "Detected: \(compactLabel)"
    }

    /// Strict parse of a server `resolvedDirection` (`en-to-es`, `fr-to-en`, ...). Nil for anything else, including `auto`.
    public static func parseResolved(_ raw: String?) -> SpanishTranslateDirection? {
        let folded = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        switch folded {
        case "en-to-es", "en-es", "englishtospanish": return .englishToSpanish
        case "es-to-en", "es-en", "spanishtoenglish": return .spanishToEnglish
        case "en-to-fr", "en-fr", "englishtofrench": return .englishToFrench
        case "fr-to-en", "fr-en", "frenchtoenglish": return .frenchToEnglish
        default: return nil
        }
    }

    /// True only for Spanish → English (the source is Spanish specifically).
    public var listensInSpanish: Bool { self == .spanishToEnglish }

    /// True only for French → English (the source is Canadian French specifically).
    public var listensInFrench: Bool { self == .frenchToEnglish }

    /// The source is the other-language slot (`spanishText`) and the output is English:
    /// Spanish → English and French → English.
    public var listensInOtherLanguage: Bool { self == .spanishToEnglish || self == .frenchToEnglish }

    public static func parse(_ raw: String?) -> SpanishTranslateDirection {
        let folded = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        switch folded {
        case "auto", "auto-detect", "autodetect":
            return .auto
        case "spanishtoenglish", "es-en", "es→en", "reverse", "spanish-to-english":
            return .spanishToEnglish
        case "englishtofrench", "en-fr", "en→fr", "english-to-french":
            return .englishToFrench
        case "frenchtoenglish", "fr-en", "fr→en", "french-to-english", "fr-to-en":
            return .frenchToEnglish
        default:
            return .englishToSpanish
        }
    }
}

/// What English translates into when Auto-detect hears English.
public enum CrewTalkPartnerLanguage: String, CaseIterable, Codable, Sendable {
    case spanish = "es"
    case french = "fr"

    public static let storageKey = "spanishTranslator.autoPartnerLanguage"

    public var compactLabel: String {
        switch self {
        case .spanish: return "ES"
        case .french: return "FR"
        }
    }

    public var uiLabel: String {
        switch self {
        case .spanish: return "Spanish"
        case .french: return "French"
        }
    }

    /// The concrete direction English takes for this partner.
    public var englishDirection: SpanishTranslateDirection {
        switch self {
        case .spanish: return .englishToSpanish
        case .french: return .englishToFrench
        }
    }

    /// `es`, `es-MX`, `fr`, `fr-CA`, `spanish`, `french`. Anything else defaults to Spanish.
    public static func parse(_ raw: String?) -> CrewTalkPartnerLanguage {
        let folded = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        let primary = folded.split(separator: "-").first.map(String.init) ?? ""
        switch primary {
        case "fr", "french": return .french
        default: return .spanish
        }
    }

    /// `EN` / `ES` / `FR` for a language tag; nil for anything else.
    static func shortCode(_ raw: String?) -> String? {
        let folded = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        let primary = folded.split(separator: "-").first.map(String.init) ?? ""
        return ["en", "es", "fr"].contains(primary) ? primary.uppercased() : nil
    }

    /// The partner implied by a detected source: Spanish or French speech switches the partner; English leaves it alone (nil).
    public static func fromDetectedSource(_ raw: String?) -> CrewTalkPartnerLanguage? {
        let folded = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        switch folded.split(separator: "-").first.map(String.init) ?? "" {
        case "es": return .spanish
        case "fr": return .french
        default: return nil
        }
    }
}

/// Remembers one helper per output language so Auto-detect can voice whichever language it hears.
public struct CrewTalkAutoRosterState: Equatable, Codable, Sendable {
    public static let englishStorageKey = "crewTalk.auto.englishCrew"
    public static let spanishStorageKey = "crewTalk.auto.spanishCrew"
    public static let frenchStorageKey = "crewTalk.auto.frenchCrew"

    public var english: CrewTalkMember
    public var spanish: CrewTalkMember
    public var french: CrewTalkMember

    public init(
        english: CrewTalkMember = .bodieHale,
        spanish: CrewTalkMember = .titoSolano,
        french: CrewTalkMember = .mathieuTremblay
    ) {
        self.english = CrewTalkAutoRosterState.valid(english, language: "en")
        self.spanish = CrewTalkAutoRosterState.valid(spanish, language: "es")
        self.french = CrewTalkAutoRosterState.valid(french, language: "fr")
    }

    public init(englishRaw: String?, spanishRaw: String?, frenchRaw: String?) {
        self.init(
            english: englishRaw.map(CrewTalkMember.parse) ?? .bodieHale,
            spanish: spanishRaw.map(CrewTalkMember.parse) ?? .titoSolano,
            french: frenchRaw.map(CrewTalkMember.parse) ?? .mathieuTremblay
        )
    }

    private static func valid(_ member: CrewTalkMember, language: String) -> CrewTalkMember {
        if member.speakLanguage == language { return member }
        switch language {
        case "es": return .titoSolano
        case "fr": return .mathieuTremblay
        default: return .bodieHale
        }
    }

    /// Output language (`en` / `es` / `fr`) a concrete direction speaks. `.auto` speaks the partner language.
    public static func outputLanguage(
        direction: SpanishTranslateDirection,
        partnerLanguage: CrewTalkPartnerLanguage = .spanish
    ) -> String {
        switch direction {
        case .auto: return partnerLanguage.rawValue
        case .englishToSpanish: return "es"
        case .englishToFrench: return "fr"
        case .spanishToEnglish, .frenchToEnglish: return "en"
        }
    }

    /// The remembered helper for the language this direction speaks.
    public func member(
        for direction: SpanishTranslateDirection,
        partnerLanguage: CrewTalkPartnerLanguage = .spanish
    ) -> CrewTalkMember {
        switch CrewTalkAutoRosterState.outputLanguage(direction: direction, partnerLanguage: partnerLanguage) {
        case "es": return spanish
        case "fr": return french
        default: return english
        }
    }

    /// Remember a pick under its own language. Anything unreleased or off-roster is ignored.
    public mutating func remember(_ member: CrewTalkMember) {
        switch member.speakLanguage {
        case "es": spanish = member
        case "fr": french = member
        default: english = member
        }
    }

    /// Same as `remember`, but only when `member` is on the roster of `direction` (never clobbers memory with a mismatched helper).
    public mutating func remember(_ member: CrewTalkMember, for direction: SpanishTranslateDirection) {
        guard direction.isAuto || CrewTalkMember.roster(for: direction).contains(member) else { return }
        remember(member)
    }

    /// Crew for a resolved server response: the server's `resolvedCrew` when it is on that direction's roster, else the remembered one.
    public func member(
        resolvedCrew: String?,
        direction: SpanishTranslateDirection,
        partnerLanguage: CrewTalkPartnerLanguage = .spanish
    ) -> CrewTalkMember {
        if let raw = resolvedCrew?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            let parsed = Self.parseExact(raw, direction: direction)
            if let parsed { return parsed }
        }
        return member(for: direction, partnerLanguage: partnerLanguage)
    }

    private static func parseExact(_ raw: String, direction: SpanishTranslateDirection) -> CrewTalkMember? {
        let roster = CrewTalkMember.roster(for: direction)
        let folded = raw.lowercased().replacingOccurrences(of: "[^a-z]", with: "", options: .regularExpression)
        // `humbertoArismendi` is both the Spanish and English helper on the server; the direction picks the case.
        if folded == "humbertoarismendi" || folded == "humberto" {
            return roster.first { $0 == .humbertoArismendi || $0 == .humbertoArismendiEnglish }
        }
        let parsed = CrewTalkMember.parse(raw)
        return roster.contains(parsed) ? parsed : nil
    }

    /// `englishCrew` / `spanishCrew` / `frenchCrew` values for `/api/translate`. The English Humberto is sent as `humbertoArismendi`, which the server accepts.
    public var requestFields: [String: String] {
        [
            "englishCrew": english == .humbertoArismendiEnglish ? CrewTalkMember.humbertoArismendi.rawValue : english.rawValue,
            "spanishCrew": spanish.rawValue,
            "frenchCrew": french.rawValue,
        ]
    }
}

/// Outcome of one `/api/translate` call (Beckify AI → Cuban / Florida LatAm Spanish).
public struct SpanishTranslationDraft: Equatable, Sendable {
    public var translation: String
    public var dialect: String
    public var sourceText: String
    public var sourceLanguage: String
    public var targetLanguage: String
    public var provider: String
    public var model: String
    public var notes: String
    /// `beckify` = cloud API; `apple` = on-device Translation framework fallback.
    public var engine: String
    /// Crew line from a newer translate payload. Nil when the field is missing or blank.
    public var personaLine: String?
    /// Crew id from a newer translate payload. Nil when the field is missing or blank.
    public var personaCrew: String?
    /// Language the server (or Apple on-device ID) heard in Auto-detect: `en`, `es`, or `fr`.
    public var detectedSource: String?
    /// The concrete direction Auto-detect resolved to.
    public var resolvedDirection: SpanishTranslateDirection?
    /// True when this result came from Auto-detect.
    public var autoDetected: Bool
    /// Crew id the server used for the resolved direction.
    public var resolvedCrew: String?

    public init(
        translation: String,
        dialect: String = "cuban_florida_latam",
        sourceText: String = "",
        sourceLanguage: String = "en",
        targetLanguage: String = "es",
        provider: String = "",
        model: String = "",
        notes: String = "",
        engine: String = "beckify",
        personaLine: String? = nil,
        personaCrew: String? = nil,
        detectedSource: String? = nil,
        resolvedDirection: SpanishTranslateDirection? = nil,
        autoDetected: Bool = false,
        resolvedCrew: String? = nil
    ) {
        self.translation = translation
        self.dialect = dialect
        self.sourceText = sourceText
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.provider = provider
        self.model = model
        self.notes = notes
        self.engine = engine
        self.personaLine = personaLine
        self.personaCrew = personaCrew
        self.detectedSource = detectedSource
        self.resolvedDirection = resolvedDirection
        self.autoDetected = autoDetected
        self.resolvedCrew = resolvedCrew
    }

    /// "Detected: FR → EN" for an Auto-detect result; nil for manual directions.
    public var detectedDirectionBadge: String? {
        guard autoDetected else { return nil }
        if let resolved = resolvedDirection, !resolved.isAuto { return resolved.compactDetectedLabel }
        let source = CrewTalkPartnerLanguage.shortCode(detectedSource ?? sourceLanguage)
        let target = CrewTalkPartnerLanguage.shortCode(targetLanguage)
        guard let source, let target, source != target else { return nil }
        return "Detected: \(source) → \(target)"
    }

    /// Result language for chrome. English for en / en-*, French for fr / fr-*, else Spanish.
    public var resultLanguageLabel: String {
        let target = targetLanguage
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if target == "en" || target.hasPrefix("en-") { return "English" }
        if target == "fr" || target.hasPrefix("fr-") { return "French" }
        return "Spanish"
    }

    public var displayDialect: String {
        let folded = dialect.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lang = resultLanguageLabel
        if folded.contains("clean") || folded.contains("polish") {
            return "\(lang) · Clean"
        }
        if folded.contains("jobsite") || folded.contains("smartass") || folded.contains("smart-ass") {
            return "\(lang) · Jobsite"
        }
        if engine == "apple" { return "On-device \(lang) (Apple)" }
        if dialect.isEmpty { return lang }
        // Never surface geographic dialect branding in UI.
        if folded.contains("cuba") || folded.contains("florida") || folded.contains("miami")
            || folded.contains("latam") || folded.contains("latin") {
            return lang
        }
        return lang
    }
}

/// Shared contract with `https://api.beckify.com/api/translate`.
/// Pure helpers for Linux tests — no UIKit / Speech / AVFoundation.
public enum SpanishTranslatorAPI {
    public static let task = "translate"
    public static let defaultAPIBase = BeckifyVisionAPI.defaultAPIBase
    public static let translatePath = "/api/translate"
    public static let speakPath = "/api/speak"
    public static let transcribePath = "/api/translate/transcribe"
    /// Server cap on the decoded clip; a 16 kHz mono AAC clip of a spoken line is far smaller.
    public static let maxTranscribeAudioBytes = 4 * 1024 * 1024
    public static let transcribeMimeType = "audio/m4a"
    public static let transcribeFilename = "crewtalk.m4a"
    /// Short neural TTS clips (cost control).
    public static let maxSpeakCharacters = 500
    /// gpt-4o-mini-tts male voice for California English.
    public static let californiaSpeakVoice = "echo"
    /// gpt-4o-mini-tts storyteller voice for Deep South English. Not `echo`.
    public static let deepSouthSpeakVoice = "ballad"
    /// `/api/speak` voiceMode for the Deep South character. English words only.
    public static let deepSouthDelivery = "deepSouth"
    public static let maxSourceCharacters = 2000

    /// Common English jobsite lines for one-tap translate → speak on the Beckify AI path.
    public static let quickTranslatePhrases: [String] = [
        "Where's the breaker?",
        "Kill the power.",
        "That's live — don't touch it.",
        "Hand me that conduit.",
        "We need more wire.",
        "Move the ladder.",
        "Watch your head.",
        "Hold this for a second.",
        "Who left this mess?",
        "Lunch break.",
        "Let's wrap it up.",
        "Can you hear me up there?",
    ]

    /// Spanish jobsite lines for one-tap translate → English speak. Same count and jobs as the English chips.
    /// Natural Cuban / Florida LatAm field speech — not Castilian textbook.
    public static let quickSpanishTranslatePhrases: [String] = [
        "¿Dónde está el breaker?",
        "Corta la corriente.",
        "Eso está vivo — no lo toques.",
        "Pásame ese conduit.",
        "Falta alambre.",
        "Mueve la escalera.",
        "Cuidado con la cabeza.",
        "Agárrame esto un segundo.",
        "¿Quién dejó este relajo?",
        "Vamos a almorzar.",
        "Ya vámonos, a recoger.",
        "¿Me oyes allá arriba?",
    ]

    /// Québécois jobsite lines for one-tap translate → English speak. Same jobs as the English chips.
    public static let quickFrenchTranslatePhrases: [String] = [
        "Où est le breaker?",
        "Coupe le courant.",
        "C'est vivant, touche pas à ça pantoute.",
        "Passe-moi le conduit.",
        "Y'a pus de fil.",
        "Tasse l'échelle.",
        "Attention à ta tête.",
        "Tiens-moi ça deux secondes.",
        "Qui a laissé ce bordel-là?",
        "On va dîner.",
        "Faque on ramasse pis on part.",
        "M'entends-tu en haut?",
    ]

    /// Auto-detect chips: four English, four Spanish, four Québécois, interleaved so one tap tests each language in turn.
    public static let quickAutoPhrases: [String] = {
        let english = [0, 1, 3, 5].map { quickTranslatePhrases[$0] }
        let spanish = [0, 2, 4, 6].map { quickSpanishTranslatePhrases[$0] }
        let french = [0, 2, 4, 6].map { quickFrenchTranslatePhrases[$0] }
        return (0..<4).flatMap { [english[$0], spanish[$0], french[$0]] }
    }()

    public static func quickPhrases(direction: SpanishTranslateDirection) -> [String] {
        switch direction {
        case .auto: return quickAutoPhrases
        case .englishToSpanish: return quickTranslatePhrases
        case .spanishToEnglish: return quickSpanishTranslatePhrases
        case .englishToFrench: return quickTranslatePhrases
        case .frenchToEnglish: return quickFrenchTranslatePhrases
        }
    }

    /// Short English attention seeds for the prominent Hey! / Get attention button.
    /// Beckify AI rewrite (Clean vs Jobsite) + `/api/speak` produce the spoken Spanish —
    /// Jobsite tends toward oye / mira / espérate energy; Clean stays polite and polished.
    /// UI labels stay generic ("Hey!", "Get attention") — no dialect branding.
    public static let attentionCallPhrases: [String] = [
        "Hey!",
        "Look!",
        "Hold up!",
        "Wait a second!",
        "Hey — over here!",
        "Look over here!",
    ]

    /// Chrome label for the attention-getter control (never dialect / geography).
    public static let attentionButtonTitle = "Hey!"
    public static let attentionButtonAccessibilityLabel = "Get attention"
    public static let attentionButtonHelp =
        "One tap — translate + speak a short attention call (Clean or Jobsite)."

    /// Shown instead of Hey! when the direction is Spanish → English.
    public static let reverseAttentionHelp =
        "Hey! is for English → Spanish and English → French. This way, speak or type Spanish or French and you’ll hear English."

    /// Rotating test pool (same lines as quick chips). Avoids immediate repeat when possible.
    public static func nextRandomTestPhrase(excluding previous: String? = nil) -> String {
        nextRandomTestPhrase(direction: .englishToSpanish, excluding: previous)
    }

    public static func nextRandomTestPhrase(
        direction: SpanishTranslateDirection,
        excluding previous: String? = nil
    ) -> String {
        let fallback: String
        switch direction {
        case .spanishToEnglish: fallback = "Hola."
        case .frenchToEnglish: fallback = "Allô."
        default: fallback = "Hello."
        }
        return nextRotatingPhrase(
            from: quickPhrases(direction: direction),
            excluding: previous,
            fallback: fallback
        )
    }

    /// Rotating attention-call English seed for one-tap translate → speak.
    public static func nextAttentionCallPhrase(excluding previous: String? = nil) -> String {
        nextRotatingPhrase(from: attentionCallPhrases, excluding: previous, fallback: "Hey!")
    }

    private static func nextRotatingPhrase(
        from pool: [String],
        excluding previous: String?,
        fallback: String
    ) -> String {
        guard !pool.isEmpty else { return fallback }
        if pool.count == 1 { return pool[0] }
        let prior = (previous ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var pick = pool.randomElement() ?? pool[0]
        var guardCount = 0
        while pick == prior, guardCount < 8 {
            pick = pool.randomElement() ?? pool[0]
            guardCount += 1
        }
        return pick
    }

    public static let disclaimer =
        "Speech stays on this device for recognition. English → Spanish is the default. Beckify AI offers Clean or Jobsite wording via api.beckify.com. Pick who you are talking with — Bodie Hale, Tito Solano, Junie Pell, Pearl, or Sloane Merritt — and that person rewrites the line into their own wording while the meaning stays. Their 16-bit sprite stays on screen, swapping idle and talk frames while audio plays. Hey! is a short attention call on English → Spanish only. If translate is unreachable, the app falls back to on-device Apple Translation on iOS 18+ in the same direction. Translation text uploads only when the Beckify path runs. Loud playback sends the short line to api.beckify.com/api/speak with that person's voice (model eleven_v3). Apple AVSpeech is the fallback if cloud TTS fails. Copy Audio and Share Audio use that clip. Free to use. Not a certified interpreter."

    /// Auto-detect addendum for the privacy / help copy.
    public static let autoDisclaimer =
        "Auto-detect hears English, Spanish, or Canadian French. In Auto-detect, the mic records a short clip that is sent to api.beckify.com to be transcribed, then discarded without saving. Typed text works offline with on-device language detection."

    public static func disclaimer(direction: SpanishTranslateDirection) -> String {
        direction.isAuto ? disclaimer + " " + autoDisclaimer : disclaimer
    }

    public static func defaultTranslateURL() -> URL? {
        translateURL(customEndpoint: nil, apiBase: defaultAPIBase)
    }

    /// Custom HTTPS URL wins. Otherwise `{apiBase}/api/translate`.
    public static func translateURL(customEndpoint: String?, apiBase: String? = defaultAPIBase) -> URL? {
        if let custom = BeckifyVisionAPI.httpsBase(customEndpoint), let url = URL(string: custom) {
            return url
        }
        guard let base = BeckifyVisionAPI.httpsBase(apiBase), !base.isEmpty else { return nil }
        return URL(string: base + translatePath)
    }


    /// Voice transcription for Auto-detect. A custom `/api/translate` URL maps to `/api/translate/transcribe`
    /// on the same host; otherwise `{apiBase}/api/translate/transcribe`.
    public static func transcribeURL(customEndpoint: String?, apiBase: String? = defaultAPIBase) -> URL? {
        if let custom = BeckifyVisionAPI.httpsBase(customEndpoint),
           var components = URLComponents(string: custom) {
            var trimmedPath = components.path
            while trimmedPath.hasSuffix("/") { trimmedPath.removeLast() }
            if trimmedPath.lowercased().hasSuffix("/api/translate") {
                components.path = trimmedPath + "/transcribe"
                if let mapped = components.url { return mapped }
            }
        }
        guard let base = BeckifyVisionAPI.httpsBase(apiBase), !base.isEmpty else { return nil }
        return URL(string: base + transcribePath)
    }

    public static func transcribeRequestBody(
        audioBase64: String,
        mimeType: String = transcribeMimeType,
        filename: String = transcribeFilename
    ) -> [String: Any] {
        [
            "audioBase64": audioBase64,
            "mimeType": mimeType,
            "filename": filename,
        ]
    }

    public static func transcribeRequestJSON(
        audioBase64: String,
        mimeType: String = transcribeMimeType,
        filename: String = transcribeFilename
    ) throws -> Data {
        try JSONSerialization.data(
            withJSONObject: transcribeRequestBody(audioBase64: audioBase64, mimeType: mimeType, filename: filename),
            options: []
        )
    }

    /// Transcript from a `/api/translate/transcribe` payload (dictionary, JSON string, or bare string),
    /// whitespace-collapsed and clamped. Nil when there is no speech.
    public static func normalizeTranscribeText(_ raw: Any?) -> String? {
        var candidate: String?
        if let dict = raw as? [String: Any] {
            candidate = stringValue(dict["text"])
        } else if let s = raw as? String {
            if let data = s.data(using: .utf8),
               let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                candidate = stringValue(dict["text"])
            } else {
                candidate = s
            }
        }
        let collapsed = (candidate ?? "")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let clamped = clampSourceText(collapsed)
        return clamped.isEmpty ? nil : clamped
    }

    public static func formatTranscribeError(
        status: Int,
        message: String?,
        endpoint: String
    ) -> String {
        let trimmed = (message ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if status == 0 {
            return "Couldn’t reach Beckify to transcribe. Check the network and try again, or type it."
        }
        if status == 422 {
            return trimmed.isEmpty ? "No speech was heard in the recording. Try again." : trimmed
        }
        if !trimmed.isEmpty { return trimmed }
        if status == 413 { return "That recording was too long. Try a shorter line." }
        if status == 415 { return "The recording format wasn’t accepted. Try again." }
        if status == 429 { return "Too many recordings right now. Wait a moment and try again." }
        if status == 404 || status == 405 {
            return "Voice transcription is not on this API host yet (HTTP \(status)). Type the line instead."
        }
        if status == 503 { return "The Beckify transcription service is missing a provider key (HTTP 503)." }
        if BeckifyVisionAPI.hostIsGitHubPages(endpoint) {
            return "GitHub Pages cannot accept transcription POSTs. Use https://api.beckify.com."
        }
        return "Voice transcription is unavailable (HTTP \(status)). Type the line instead."
    }

    public static func defaultSpeakURL() -> URL? {
        speakURL(customEndpoint: nil, apiBase: defaultAPIBase)
    }

    /// Neural TTS endpoint. Custom HTTPS URL that ends with `/api/translate` maps to `/api/speak`
    /// on the same host; other custom URLs still fall back to `{apiBase}/api/speak` so a private
    /// translate proxy without TTS does not break loud playback.
    public static func speakURL(customEndpoint: String?, apiBase: String? = defaultAPIBase) -> URL? {
        if let custom = BeckifyVisionAPI.httpsBase(customEndpoint), let url = URL(string: custom) {
            let absolute = url.absoluteString
            if absolute.lowercased().contains("/api/translate") {
                let mapped = absolute.replacingOccurrences(
                    of: "/api/translate",
                    with: speakPath,
                    options: [.caseInsensitive]
                )
                if let speak = URL(string: mapped) { return speak }
            }
        }
        guard let base = BeckifyVisionAPI.httpsBase(apiBase), !base.isEmpty else { return nil }
        return URL(string: base + speakPath)
    }

    public static func speakRequestBody(
        text: String,
        voiceMode: SpanishVoiceMode = .jobsite,
        voice: String? = nil,
        format: String = "mp3",
        language: String = "",
        delivery: String? = nil,
        crew: CrewTalkMember? = nil
    ) -> [String: Any] {
        if let crew {
            var resolvedLanguage = language.trimmingCharacters(in: .whitespacesAndNewlines)
            if resolvedLanguage.isEmpty { resolvedLanguage = crew.speakLanguage }
            var body: [String: Any] = [
                "task": "speak",
                "text": text,
                "voice": crew.voiceID,
                "model": CrewTalkMember.speakModel,
                "format": format,
                "language": resolvedLanguage,
                "voiceMode": voiceMode.apiValue,
                "mode": voiceMode.apiValue,
            ]
            if crew == .juniePell {
                body["stability"] = CrewTalkMember.junieSpeakStability
                body["similarity_boost"] = CrewTalkMember.junieSpeakSimilarity
                body["style"] = CrewTalkMember.junieSpeakStyle
                body["speed"] = CrewTalkMember.junieSpeakSpeed
            }
            return body
        }
        let passedVoice = (voice ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var resolvedLanguage = language.trimmingCharacters(in: .whitespacesAndNewlines)
        if resolvedLanguage.isEmpty { resolvedLanguage = "es" }
        let foldedDelivery = (delivery ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        let isDeepSouth = foldedDelivery == "deepsouth"
        if isDeepSouth { resolvedLanguage = "en" }
        let modeValue = isDeepSouth ? deepSouthDelivery : voiceMode.apiValue
        let resolvedVoice: String
        if isDeepSouth {
            resolvedVoice = deepSouthSpeakVoice
        } else if !passedVoice.isEmpty {
            resolvedVoice = passedVoice
        } else {
            resolvedVoice = voiceMode.defaultSpeakVoice(language: resolvedLanguage)
        }
        return [
            "task": "speak",
            "text": text,
            "voice": resolvedVoice,
            "format": format,
            "language": resolvedLanguage,
            "voiceMode": modeValue,
            "mode": modeValue,
        ]
    }

    public static func speakRequestJSON(
        text: String,
        voiceMode: SpanishVoiceMode = .jobsite,
        voice: String? = nil,
        format: String = "mp3",
        language: String = "",
        delivery: String? = nil,
        crew: CrewTalkMember? = nil
    ) throws -> Data {
        try JSONSerialization.data(
            withJSONObject: speakRequestBody(
                text: text,
                voiceMode: voiceMode,
                voice: voice,
                format: format,
                language: language,
                delivery: delivery,
                crew: crew
            ),
            options: []
        )
    }

    public static func clampSpeakText(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= maxSpeakCharacters { return trimmed }
        let end = trimmed.index(trimmed.startIndex, offsetBy: maxSpeakCharacters)
        return String(trimmed[..<end])
    }

    public static func formatSpeakError(
        status: Int,
        message: String?,
        endpoint: String
    ) -> String {
        let trimmed = (message ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if status == 0 {
            return trimmed.isEmpty
                ? "Could not reach the Beckify speak API. Falling back to Apple TTS."
                : trimmed
        }
        if !trimmed.isEmpty { return trimmed }
        if status == 404 || status == 405 {
            return "Speak is not on this API host yet (HTTP \(status)). Redeploy api.beckify.com, or Apple TTS will play."
        }
        if status == 429 {
            return "Too many speak requests right now. Using Apple TTS this time."
        }
        if status == 503 {
            return "The Beckify speak API is missing a provider key (HTTP 503)."
        }
        if BeckifyVisionAPI.hostIsGitHubPages(endpoint) {
            return "GitHub Pages cannot accept speak POSTs. Use https://api.beckify.com."
        }
        return "The Beckify speak API is unavailable (HTTP \(status))."
    }

    /// Token only for a custom HTTPS endpoint; the default Beckify API gets none.
    public static func authorizationToken(customEndpoint: String?, token: String) -> String {
        guard BeckifyVisionAPI.httpsBase(customEndpoint) != nil else { return "" }
        return token.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Token only when `url` actually targets the configured custom HTTPS host (never leaked to a fallback host).
    public static func authorizationToken(for url: URL, customEndpoint: String?, token: String) -> String {
        guard let custom = BeckifyVisionAPI.httpsBase(customEndpoint),
              let customURL = URL(string: custom),
              let customHost = customURL.host?.lowercased(),
              let targetHost = url.host?.lowercased(),
              customHost == targetHost,
              customURL.port == url.port else {
            return ""
        }
        return token.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func requestBody(
        text: String,
        sourceLanguage: String = "en",
        targetLanguage: String = "es",
        voiceMode: SpanishVoiceMode = .jobsite,
        crew: CrewTalkMember? = nil,
        partnerLanguage: CrewTalkPartnerLanguage? = nil,
        englishCrew: CrewTalkMember? = nil,
        spanishCrew: CrewTalkMember? = nil,
        frenchCrew: CrewTalkMember? = nil
    ) -> [String: Any] {
        var body: [String: Any] = [
            "task": task,
            "text": text,
            "sourceText": text,
            "sourceLanguage": sourceLanguage,
            "targetLanguage": targetLanguage,
            "dialect": voiceMode.dialectHint,
            "voiceMode": voiceMode.apiValue,
            "mode": voiceMode.apiValue,
        ]
        // Spanish -> English: the server renders the meaning in this helper's voice.
        if let crew, crew.speakLanguage == "en" { body["crew"] = crew.rawValue }
        // English -> Spanish: Humberto gets polished Venezuelan (Caracas) Spanish instead of the Cuban prompt.
        if crew == .humbertoArismendi { body["crew"] = crew?.rawValue }
        // English -> French: the crew field picks Mathieu (professional) or Steve (vulgar) on the server.
        if let crew, crew.speakLanguage == "fr" { body["crew"] = crew.rawValue }
        // Auto-detect: the server picks the direction, so send the partner language and one helper per output language.
        if sourceLanguage.lowercased() == "auto" {
            body["sourceLanguage"] = "auto"
            body["partnerLanguage"] = (partnerLanguage ?? .spanish).rawValue
            if let englishCrew, englishCrew.speakLanguage == "en" {
                // The English Humberto is the same person as `humbertoArismendi` on the server.
                body["englishCrew"] = englishCrew == .humbertoArismendiEnglish
                    ? CrewTalkMember.humbertoArismendi.rawValue
                    : englishCrew.rawValue
            }
            if let spanishCrew, spanishCrew.speakLanguage == "es" { body["spanishCrew"] = spanishCrew.rawValue }
            if let frenchCrew, frenchCrew.speakLanguage == "fr" { body["frenchCrew"] = frenchCrew.rawValue }
        }
        return body
    }

    /// English line shown and spoken for Spanish -> English: the server's in-character
    /// rendering when present, else the plain translation. Never a canned stock line.
    public static func englishResultLine(draft: SpanishTranslationDraft, crew: CrewTalkMember) -> String {
        if crew.speakLanguage == "en",
           let persona = draft.personaLine?.trimmingCharacters(in: .whitespacesAndNewlines),
           !persona.isEmpty {
            return persona
        }
        return draft.translation
    }

    public static func requestJSON(
        text: String,
        sourceLanguage: String = "en",
        targetLanguage: String = "es",
        voiceMode: SpanishVoiceMode = .jobsite,
        crew: CrewTalkMember? = nil,
        partnerLanguage: CrewTalkPartnerLanguage? = nil,
        englishCrew: CrewTalkMember? = nil,
        spanishCrew: CrewTalkMember? = nil,
        frenchCrew: CrewTalkMember? = nil
    ) throws -> Data {
        try JSONSerialization.data(
            withJSONObject: requestBody(
                text: text,
                sourceLanguage: sourceLanguage,
                targetLanguage: targetLanguage,
                voiceMode: voiceMode,
                crew: crew,
                partnerLanguage: partnerLanguage,
                englishCrew: englishCrew,
                spanishCrew: spanishCrew,
                frenchCrew: frenchCrew
            ),
            options: []
        )
    }

    /// The register to request from `/api/translate` when `crew` will voice the result.
    /// The Jobsite prompt is Cuban and requires hard profanity on every line, which is
    /// Tito's character. Lupita is Mexican Spanish with no heavy profanity, so her
    /// unmatched lines ask for the clean register instead.
    public static func translateVoiceMode(requested: SpanishVoiceMode, crew: CrewTalkMember) -> SpanishVoiceMode {
        // Humberto: the server swaps in its Venezuelan prompt when `crew` is sent; without it,
        // clean keeps Tito's Cuban profanity ceiling off his lines.
        (crew == .lupitaReyes || crew == .humbertoArismendi || crew.speakLanguage == "fr") ? .clean : requested
    }

    /// The `fallback` slot for the dock and Speak while the person has typed a line but
    /// no translation exists yet. A Spanish or French voice must never be handed the raw typed
    /// English, so its fallback stays empty until the translation arrives.
    public static func dockFallbackLine(crew: CrewTalkMember, typed: String) -> String {
        crew.speaksTranslatedLanguage ? "" : typed
    }

    public static func clampSourceText(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= maxSourceCharacters { return trimmed }
        let end = trimmed.index(trimmed.startIndex, offsetBy: maxSourceCharacters)
        return String(trimmed[..<end])
    }

    /// Sticky / phase label after a successful Beckify API translation.
    public static let statusViaBeckifyAI = "Translated via Beckify AI"
    /// Sticky / phase label after a successful on-device Apple Translation fallback.
    public static let statusOnDevice = "Translated on device"

    /// Minimum OS for Apple TranslationSession (Translation framework).
    public static let onDeviceTranslationMinimumOS = "iOS 18"

    /// Preferred Apple Translation Spanish identifiers (LatAm / Florida-relevant first).
    public static let preferredAppleSpanishLanguageIDs: [String] = [
        "es-MX",
        "es-US",
        "es-419",
        "es",
    ]

    /// Preferred Apple Translation English identifiers for Spanish → English.
    public static let preferredAppleEnglishLanguageIDs: [String] = [
        "en-US",
        "en",
        "en-GB",
    ]

    /// Preferred Apple Translation French identifiers. Canadian French first; plain `fr` is
    /// the same Apple language pack on devices that do not list a regional variant.
    public static let preferredAppleFrenchLanguageIDs: [String] = [
        "fr-CA",
        "fr",
        "fr-FR",
    ]

    /// Source/target candidates for an on-device `TranslationSession` in `direction`.
    /// First entry of each list is the default if nothing is installed.
    public static func appleTranslationCandidates(
        direction: SpanishTranslateDirection
    ) -> (sources: [String], targets: [String]) {
        switch direction {
        case .auto, .englishToSpanish:
            // Auto has no languages until detection resolves a concrete direction; Spanish is the default partner.
            return (["en"], preferredAppleSpanishLanguageIDs)
        case .spanishToEnglish:
            return (preferredAppleSpanishLanguageIDs, preferredAppleEnglishLanguageIDs)
        case .frenchToEnglish:
            return (preferredAppleFrenchLanguageIDs, preferredAppleEnglishLanguageIDs)
        case .englishToFrench:
            return (["en"], preferredAppleFrenchLanguageIDs)
        }
    }

    public static func appleOnDeviceDraft(
        translation: String,
        sourceText: String,
        targetLanguageID: String = "es",
        sourceLanguageID: String = "en"
    ) -> SpanishTranslationDraft {
        let target = targetLanguageID.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = sourceLanguageID.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetEnglish = target.lowercased().hasPrefix("en")
        let targetFrench = target.lowercased().hasPrefix("fr")
        let languageName = targetEnglish ? "English" : (targetFrench ? "French" : "Spanish")
        return SpanishTranslationDraft(
            translation: translation.trimmingCharacters(in: .whitespacesAndNewlines),
            dialect: targetEnglish ? "apple_on_device_en" : (targetFrench ? "apple_on_device_fr" : "apple_on_device_es"),
            sourceText: sourceText,
            sourceLanguage: source.isEmpty ? (targetEnglish ? "es" : "en") : source,
            targetLanguage: target.isEmpty ? (targetEnglish ? "en" : "es") : target,
            provider: "apple",
            model: "TranslationSession",
            notes: targetFrench
                ? "On-device Apple Translation. Generic French — not the Montréal crew wording."
                : "On-device Apple Translation. Generic \(languageName) — not the Beckify AI Clean/Jobsite cloud rewrite.",
            engine: "apple"
        )
    }

    /// Network / HTTP failures that should trigger on-device fallback.
    /// Recoverable: transport (0), missing route (404/405), timeout (408), rate limit (429), and 5xx.
    /// Not recoverable on device: bad payload (400), auth (401/403), and oversize (413).
    /// Any other non-2xx still falls back. 2xx does not.
    public static func shouldAttemptOnDeviceFallback(httpStatus: Int) -> Bool {
        if (200..<300).contains(httpStatus) { return false }
        switch httpStatus {
        case 0, 404, 405, 408, 429:
            return true
        case 400, 401, 403, 413:
            return false
        default:
            return true
        }
    }

    public static func onDeviceUnavailableMessage(apiError: String?) -> String {
        let api = (apiError ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let need = "On-device Apple Translation needs \(onDeviceTranslationMinimumOS) or later (or languages are not installed). English stays on screen for retry."
        if api.isEmpty { return need }
        return "\(api) \(need)"
    }

    public static func bothPathsFailedMessage(apiError: String?, onDeviceError: String?) -> String {
        let api = (apiError ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let device = (onDeviceError ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        switch (api.isEmpty, device.isEmpty) {
        case (false, false):
            return "Beckify AI: \(api) On-device: \(device)"
        case (false, true):
            return api
        case (true, false):
            return "On-device translation failed: \(device)"
        case (true, true):
            return "Translation failed. Check the network or install English ↔ Spanish in Apple Translate, then try again."
        }
    }

    public static func normalizeDraft(_ raw: Any?, fallbackSource: String = "") -> SpanishTranslationDraft? {
        let object: [String: Any]
        if let dict = raw as? [String: Any] {
            object = dict
        } else if let s = raw as? String,
                  let data = s.data(using: .utf8),
                  let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            object = dict
        } else {
            return nil
        }

        let translation = firstNonEmpty(
            stringValue(object["translation"]),
            stringValue(object["translatedText"]),
            stringValue(object["spanish"]),
            stringValue(object["text"])
        )
        guard !translation.isEmpty else { return nil }

        let source = firstNonEmpty(
            stringValue(object["sourceText"]),
            stringValue(object["text"]),
            fallbackSource
        )

        return SpanishTranslationDraft(
            translation: translation,
            dialect: stringValue(object["dialect"]) ?? "cuban_florida_latam",
            sourceText: source,
            sourceLanguage: stringValue(object["sourceLanguage"]) ?? "en",
            targetLanguage: stringValue(object["targetLanguage"]) ?? "es",
            provider: stringValue(object["provider"]) ?? "",
            model: stringValue(object["model"]) ?? "",
            notes: stringValue(object["notes"]) ?? "",
            engine: "beckify",
            personaLine: stringValue(object["personaLine"]),
            personaCrew: stringValue(object["personaCrew"]),
            detectedSource: stringValue(object["detectedSource"]),
            resolvedDirection: SpanishTranslateDirection.parseResolved(stringValue(object["resolvedDirection"])),
            autoDetected: (object["autoDetected"] as? Bool) ?? (stringValue(object["detectedSource"]) != nil),
            resolvedCrew: stringValue(object["resolvedCrew"])
        )
    }

    public static func formatTranslateError(
        status: Int,
        message: String?,
        endpoint: String
    ) -> String {
        let trimmed = (message ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if status == 0 {
            return trimmed.isEmpty
                ? "Could not reach the Beckify translate API. Check the network, then try again."
                : trimmed
        }
        if !trimmed.isEmpty { return trimmed }
        if status == 404 || status == 405 {
            return "Translate is not on this API host yet (HTTP \(status)). Use https://api.beckify.com after a Vercel redeploy, or enter a custom HTTPS translate URL."
        }
        if status == 429 {
            return "Too many translations right now. Wait a moment and try again."
        }
        if status == 503 {
            return "The Beckify translate API is missing a provider key (HTTP 503)."
        }
        if BeckifyVisionAPI.hostIsGitHubPages(endpoint) {
            return "GitHub Pages cannot accept translate POSTs. Use https://api.beckify.com."
        }
        return "The Beckify translate API is unavailable (HTTP \(status))."
    }

    // MARK: - Voice locale ranking (Florida / Cuban jobsite TTS)

    /// Preferred `AVSpeechSynthesisVoice.language` codes, best first.
    /// Apple does not ship a dedicated Cuban (`es-CU`) voice on most devices;
    /// `es-US` / `es-MX` are the Florida / LatAm choices, then other LatAm, then Spain.
    public static let preferredSpanishVoiceLanguages: [String] = [
        "es-US",
        "es-MX",
        "es-CO",
        "es-AR",
        "es-CL",
        "es-PE",
        "es-VE",
        "es-419",
        "es-ES",
        "es",
    ]

    /// Speech rate multiplier vs `AVSpeechUtteranceDefaultSpeechRate` for noisy sites.
    public static let jobsiteSpeechRateFactor: Float = 0.84
    /// Slight pitch drop so male system voices read a bit thicker / deeper.
    public static let jobsitePitchMultiplier: Float = 0.86

    /// Device voices cannot reproduce the cloud voice's rasp; keep the fallback intelligible.
    public static func speechRateFactor(voiceMode: SpanishVoiceMode) -> Float {
        voiceMode == .jobsite ? jobsiteSpeechRateFactor : 0.94
    }

    public static func speechPitchMultiplier(voiceMode: SpanishVoiceMode) -> Float {
        voiceMode == .jobsite ? jobsitePitchMultiplier : 1.0
    }

    /// Score a voice language for Florida Cuban / LatAm preference. Higher is better.
    public static func spanishVoiceScore(language: String) -> Int {
        let folded = language.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        guard folded.hasPrefix("es") else { return -1 }
        for (index, preferred) in preferredSpanishVoiceLanguages.enumerated() {
            if folded == preferred.lowercased() {
                return 1000 - index
            }
        }
        if folded.hasPrefix("es-us") { return 999 }
        if folded.hasPrefix("es-mx") { return 998 }
        if folded.hasPrefix("es-") && folded != "es-es" { return 500 }
        if folded == "es" || folded.hasPrefix("es-es") { return 100 }
        return 50
    }

    /// Preferred `AVSpeechSynthesisVoice.language` codes for English playback, best first.
    public static let preferredEnglishVoiceLanguages: [String] = [
        "en-US",
        "en-GB",
        "en-AU",
        "en-CA",
        "en",
    ]

    public static func englishVoiceScore(language: String) -> Int {
        let folded = normalizeLocaleID(language)
        guard localePrimary(folded) == "en" else { return -1 }
        for (index, preferred) in preferredEnglishVoiceLanguages.enumerated() {
            if folded == preferred.lowercased() {
                return 1000 - index
            }
        }
        if folded.hasPrefix("en-us") { return 999 }
        if folded.hasPrefix("en-gb") { return 900 }
        if folded.hasPrefix("en-") { return 500 }
        if folded == "en" { return 100 }
        return 50
    }

    public static func bestEnglishVoiceLanguage(from languages: [String]) -> String? {
        let ranked = languages
            .map { ($0, englishVoiceScore(language: $0)) }
            .filter { $0.1 >= 0 }
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                return lhs.0 < rhs.0
            }
        return ranked.first?.0
    }

    /// Male + en-US first, same shape as `jobsiteVoiceScore` for Spanish.
    public static func englishPlaybackVoiceScore(language: String, genderRaw: Int, qualityRaw: Int) -> Int {
        let locale = englishVoiceScore(language: language)
        guard locale >= 0 else { return -1 }
        let genderBonus: Int
        switch genderRaw {
        case 1: genderBonus = 5000
        case 0: genderBonus = 1000
        default: genderBonus = 0
        }
        return genderBonus + locale * 10 + max(0, qualityRaw)
    }

    public static func englishVoiceFallbackNote(
        selectedLanguage: String?,
        genderLabel: String? = nil,
        voiceName: String? = nil
    ) -> String {
        let lang = (selectedLanguage ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if lang.isEmpty {
            return "No English system voice found for Apple fallback. Install an English voice in Settings → Accessibility → Spoken Content → Voices. Prefers neural crew speech from api.beckify.com/api/speak."
        }
        let gender = (genderLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let name = (voiceName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let who = name.isEmpty ? lang : "\(name) (\(lang))"
        let sex: String
        if gender == "male" {
            sex = "male"
        } else if gender == "female" {
            sex = "female"
        } else {
            sex = "system"
        }
        let folded = normalizeLocaleID(lang)
        let localeNote = folded.hasPrefix("en-us") ? "en-US" : folded
        return "Apple fallback: \(who), \(sex), \(localeNote). Prefers the selected crew voice from api.beckify.com when reachable. Device voices approximate pace only."
    }

    /// Preferred `AVSpeechSynthesisVoice.language` codes for Mathieu's Apple fallback, best first.
    /// Canadian French first; France French is an acceptable stand-in.
    public static let preferredFrenchVoiceLanguages: [String] = [
        "fr-CA",
        "fr-FR",
        "fr",
    ]

    public static func frenchVoiceScore(language: String) -> Int {
        let folded = normalizeLocaleID(language)
        guard localePrimary(folded) == "fr" else { return -1 }
        for (index, preferred) in preferredFrenchVoiceLanguages.enumerated() {
            if folded == preferred.lowercased() {
                return 1000 - index
            }
        }
        if folded.hasPrefix("fr-ca") { return 1000 }
        return 500
    }

    /// Male + fr-CA first, same shape as `englishPlaybackVoiceScore`.
    public static func frenchPlaybackVoiceScore(language: String, genderRaw: Int, qualityRaw: Int) -> Int {
        let locale = frenchVoiceScore(language: language)
        guard locale >= 0 else { return -1 }
        let genderBonus: Int
        switch genderRaw {
        case 1: genderBonus = 5000
        case 0: genderBonus = 1000
        default: genderBonus = 0
        }
        return genderBonus + locale * 10 + max(0, qualityRaw)
    }

    public static func bestFrenchVoiceLanguage(from languages: [String]) -> String? {
        let ranked = languages
            .map { ($0, frenchVoiceScore(language: $0)) }
            .filter { $0.1 >= 0 }
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                return lhs.0 < rhs.0
            }
        return ranked.first?.0
    }

    public static func frenchVoiceFallbackNote(
        selectedLanguage: String?,
        genderLabel: String? = nil,
        voiceName: String? = nil
    ) -> String {
        let lang = (selectedLanguage ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if lang.isEmpty {
            return "No French system voice found for Apple fallback. Install a French (Canada) voice in Settings → Accessibility → Spoken Content → Voices. Prefers neural crew speech from api.beckify.com/api/speak."
        }
        let name = (voiceName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let who = name.isEmpty ? lang : "\(name) (\(lang))"
        let gender = (genderLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let sex = (gender == "male" || gender == "female") ? gender : "system"
        let localeNote = normalizeLocaleID(lang).hasPrefix("fr-ca") ? "fr-CA" : "closest French — add a French (Canada) voice in Spoken Content"
        return "Apple fallback: \(who), \(sex), \(localeNote). Prefers the selected crew voice from api.beckify.com when reachable. Device voices approximate pace only."
    }

    /// Apple `AVSpeechSynthesisVoice` locale for a `/api/speak` language: fr-CA, es-US, or en-US.
    public static func appleVoiceLocale(speakLanguage: String) -> String {
        switch localePrimary(speakLanguage) {
        case "fr": return "fr-CA"
        case "es": return "es-US"
        default: return "en-US"
        }
    }

    public static func normalizeLocaleID(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
    }

    public static func localePrimary(_ raw: String) -> String {
        let folded = normalizeLocaleID(raw)
        return folded.split(separator: "-").first.map(String.init) ?? folded
    }

    /// Combined rank for jobsite playback: male + LatAm locale + higher quality first.
    /// `genderRaw` matches `AVSpeechSynthesisVoiceGender.rawValue` (1 = male, 2 = female, 0 = unspecified on Apple platforms).
    public static func jobsiteVoiceScore(language: String, genderRaw: Int, qualityRaw: Int) -> Int {
        let locale = spanishVoiceScore(language: language)
        guard locale >= 0 else { return -1 }
        let genderBonus: Int
        switch genderRaw {
        case 1: genderBonus = 5000  // male
        case 0: genderBonus = 1000  // unspecified
        default: genderBonus = 0    // female / other
        }
        return genderBonus + locale * 10 + max(0, qualityRaw)
    }

    /// Preferred on-device Speech locales for Spanish → English (es-US, then es-MX, then es, then other Spanish).
    public static let preferredSpanishSpeechLocales: [String] = [
        "es-US",
        "es-MX",
        "es",
        "es-419",
        "es-CO",
        "es-AR",
        "es-CL",
        "es-PE",
        "es-VE",
        "es-ES",
    ]

    /// Preferred on-device Speech locales for French → English (Canadian French first).
    public static let preferredFrenchSpeechLocales: [String] = [
        "fr-CA",
        "fr",
        "fr-FR",
    ]

    public static let preferredEnglishSpeechLocales: [String] = [
        "en-US",
        "en-GB",
        "en-AU",
        "en",
    ]

    public static func speechLocaleCandidates(direction: SpanishTranslateDirection) -> [String] {
        switch direction {
        case .auto:
            // Dictation is one language at a time: English first, then the other two.
            var seen = Set<String>()
            return (preferredEnglishSpeechLocales + preferredSpanishSpeechLocales + preferredFrenchSpeechLocales)
                .filter { seen.insert($0).inserted }
        case .englishToSpanish: return preferredEnglishSpeechLocales
        case .spanishToEnglish: return preferredSpanishSpeechLocales
        case .englishToFrench: return preferredEnglishSpeechLocales
        case .frenchToEnglish: return preferredFrenchSpeechLocales
        }
    }

    /// Best installed Speech locale for `direction`, or nil when that language is not available.
    /// `available` is typically `SFSpeechRecognizer.supportedLocales()` identifiers (`es-US` or `es_US`).
    public static func bestSpeechLocale(direction: SpanishTranslateDirection, available: [String]) -> String? {
        let prefix: String
        switch direction {
        case .spanishToEnglish: prefix = "es"
        case .frenchToEnglish: prefix = "fr"
        default: prefix = "en"
        }
        let matches = available.filter { localePrimary($0) == prefix }
        guard !matches.isEmpty else { return nil }
        for candidate in speechLocaleCandidates(direction: direction) {
            let wanted = normalizeLocaleID(candidate)
            if let exact = matches.first(where: { normalizeLocaleID($0) == wanted }) {
                return exact
            }
        }
        return matches.sorted { lhs, rhs in
            let l = speechScore(direction: direction, language: lhs)
            let r = speechScore(direction: direction, language: rhs)
            if l != r { return l > r }
            return lhs < rhs
        }.first
    }

    private static func speechScore(direction: SpanishTranslateDirection, language: String) -> Int {
        switch direction {
        case .spanishToEnglish: return spanishVoiceScore(language: language)
        case .frenchToEnglish: return frenchVoiceScore(language: language)
        default: return englishVoiceScore(language: language)
        }
    }

    public static func speechUnavailableMessage(direction: SpanishTranslateDirection) -> String {
        if direction.isAuto {
            return "Couldn’t start recording. Allow the microphone in Settings, or type the line."
        }
        if direction.listensInSpanish {
            return "Spanish speech recognition isn’t available on this device. Type the Spanish, or add a Spanish dictation language in Settings."
        }
        if direction.listensInFrench {
            return "French speech recognition isn’t available on this device. Type the French, or add a French (Canada) dictation language in Settings."
        }
        return "English speech recognition is not available on this device right now."
    }

    public static func emptySourceMessage(direction: SpanishTranslateDirection) -> String {
        if direction.isAuto {
            return "Say or type something in English, Spanish, or French first."
        }
        if direction.listensInSpanish {
            return "Say or type something in Spanish first."
        }
        if direction.listensInFrench {
            return "Say or type something in French first."
        }
        return "Say or type something in English first."
    }

    public static func modeHelp(direction: SpanishTranslateDirection, voiceMode: SpanishVoiceMode) -> String {
        let register = voiceMode == .clean
            ? "Clean keeps the wording polished and warm. Jobsite keeps it direct on a noisy site."
            : "Jobsite keeps the wording direct on a noisy site. Clean keeps it polished and warm."
        if direction.isAuto {
            return register + " Who speaks is the person you pick for the language that comes out."
        }
        if direction.listensInOtherLanguage {
            return register + " Who speaks is the person you pick."
        }
        return register + " Who speaks is the person you pick."
    }

    /// Dialect flavor for the selected person. Not the dock Speak string.
    /// English crew rewrites English. Tito rewrites into jobsite Spanish.
    public static func lineForCrew(
        crew: CrewTalkMember,
        english: String,
        spanish: String,
        fallback: String
    ) -> String {
        let englishLine = english.trimmingCharacters(in: .whitespacesAndNewlines)
        let spanishLine = spanish.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackLine = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
        let source: String
        if crew.speaksTranslatedLanguage {
            if !englishLine.isEmpty { source = englishLine }
            else if !spanishLine.isEmpty { source = spanishLine }
            else { source = fallbackLine }
        } else if !englishLine.isEmpty {
            source = englishLine
        } else if !fallbackLine.isEmpty {
            source = fallbackLine
        } else {
            source = spanishLine
        }
        return CrewDialectRewrite.rewrite(crew: crew, raw: source)
    }

    /// Dock Speak string: the other language for the active direction.
    /// A matching Cuban/Mexican template is the Spanish result. Unmatched Tito
    /// (empty rewrite, A2) uses the API Spanish, then fallback — never "".
    /// Bodie/Junie/Pearl/Sloane show the translated other-language line.
    public static func spokenAnswerForDock(
        crew: CrewTalkMember,
        direction: SpanishTranslateDirection,
        english: String,
        spanish: String,
        fallback: String
    ) -> String {
        let answer = spokenAnswerForDockBase(crew: crew, direction: direction, english: english, spanish: spanish, fallback: fallback)
        return TitoVoiceVariety.voiced(crew: crew, answer)
    }

    private static func spokenAnswerForDockBase(
        crew: CrewTalkMember,
        direction: SpanishTranslateDirection,
        english: String,
        spanish: String,
        fallback: String
    ) -> String {
        let englishLine = english.trimmingCharacters(in: .whitespacesAndNewlines)
        let spanishLine = spanish.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackLine = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
        if crew.speaksTranslatedLanguage {
            let rewrite = lineForCrew(crew: crew, english: englishLine, spanish: spanishLine, fallback: fallbackLine)
            if !rewrite.isEmpty { return rewrite }
            if !spanishLine.isEmpty { return spanishLine }
            return fallbackLine
        }
        if direction.listensInOtherLanguage {
            if !englishLine.isEmpty { return englishLine }
            if !fallbackLine.isEmpty { return fallbackLine }
            return spanishLine
        }
        if !spanishLine.isEmpty { return spanishLine }
        if !fallbackLine.isEmpty { return fallbackLine }
        return englishLine
    }

    /// Short dialect flavor under the dock answer. Empty for Tito (rewrite is the answer).
    public static func dialectHelperLine(
        crew: CrewTalkMember,
        direction: SpanishTranslateDirection,
        english: String,
        spanish: String,
        fallback: String
    ) -> String {
        if crew.speaksTranslatedLanguage { return "" }
        // Spanish -> English: the main line is already in character (server). No
        // local template / stock line underneath it.
        if direction.listensInOtherLanguage { return "" }
        let flavor = lineForCrew(crew: crew, english: english, spanish: spanish, fallback: fallback)
        let spoken = spokenAnswerForDockBase(
            crew: crew,
            direction: direction,
            english: english,
            spanish: spanish,
            fallback: fallback
        )
        if flavor.isEmpty || flavor == spoken { return "" }
        return flavor
    }

    /// What Speak must say: the dialect / other-language / rewritten line on screen.
    /// Never the raw text field. English helpers speak their rewrite even when the
    /// dock's big line is still the typed sentence (translation not back yet).
    public static func lineToSpeak(
        crew: CrewTalkMember,
        direction: SpanishTranslateDirection,
        english: String,
        spanish: String,
        fallback: String
    ) -> String {
        let line = lineToSpeakBase(crew: crew, direction: direction, english: english, spanish: spanish, fallback: fallback)
        return TitoVoiceVariety.voiced(crew: crew, line)
    }

    private static func lineToSpeakBase(
        crew: CrewTalkMember,
        direction: SpanishTranslateDirection,
        english: String,
        spanish: String,
        fallback: String
    ) -> String {
        // Spanish -> English: the Spanish speaker's words must come out as the
        // translated English line. The persona rephrase stays on screen only;
        // speaking it replaced the translation with a canned helper line
        // ("...easy does it", "when you have a moment...").
        if direction.listensInOtherLanguage && !crew.speaksTranslatedLanguage {
            let englishLine = english.trimmingCharacters(in: .whitespacesAndNewlines)
            if !englishLine.isEmpty { return englishLine }
        }
        let helper = dialectHelperLine(
            crew: crew,
            direction: direction,
            english: english,
            spanish: spanish,
            fallback: fallback
        )
        if !helper.isEmpty { return helper }
        let dock = spokenAnswerForDockBase(
            crew: crew,
            direction: direction,
            english: english,
            spanish: spanish,
            fallback: fallback
        )
        let rewrite = lineForCrew(crew: crew, english: english, spanish: spanish, fallback: fallback)
        let source = (direction.listensInOtherLanguage ? spanish : english)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let dockTrim = dock.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rewrite.isEmpty {
            let rewriteIsRaw = !source.isEmpty && rewrite.compare(source, options: .caseInsensitive) == .orderedSame
            let dockIsRaw = dockTrim.isEmpty || (!source.isEmpty && dockTrim.compare(source, options: .caseInsensitive) == .orderedSame)
            if dockIsRaw && !rewriteIsRaw { return rewrite }
        }
        if !dockTrim.isEmpty { return dockTrim }
        if !rewrite.isEmpty { return rewrite }
        // A2: Tito and Lupita have no template for unmatched text. Speak the API
        // Spanish, else the fallback, so Speak is not handed "" after a successful translate.
        if crew.speaksTranslatedLanguage {
            let spanishLine = spanish.trimmingCharacters(in: .whitespacesAndNewlines)
            if !spanishLine.isEmpty { return spanishLine }
            let fallbackLine = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
            if !fallbackLine.isEmpty { return fallbackLine }
        }
        return rewrite
    }

    /// What to do once a draft is applied. `.speak` leaves `.translating`.
    /// `.ready` is the empty-text escape so translate cannot stick.
    public enum FinishSpeak: Equatable, Sendable {
        case speak(String)
        case ready
    }

    /// Prefer the dock/speak line. If that is empty, speak `draftTranslation`.
    /// If both are empty, finish `.ready` instead of staying in translating.
    public static func finishSpeakAfterDraft(
        crew: CrewTalkMember,
        direction: SpanishTranslateDirection,
        english: String,
        spanish: String,
        draftTranslation: String
    ) -> FinishSpeak {
        var spoken = lineToSpeak(
            crew: crew,
            direction: direction,
            english: english,
            spanish: spanish,
            fallback: draftTranslation
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        if spoken.isEmpty {
            spoken = draftTranslation.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        spoken = clampSpeakText(spoken)
        if spoken.isEmpty { return .ready }
        return .speak(spoken)
    }

    /// BCP-47 language for `lineToSpeak`. English rewrites stay English even when
    /// the direction's other language is Spanish. Tito stays Spanish.
    public static func speakLanguageForLineToSpeak(
        crew: CrewTalkMember,
        direction: SpanishTranslateDirection,
        english: String,
        spanish: String,
        fallback: String
    ) -> String {
        // Spanish and French speakers always speak their own language, never English.
        if crew.speaksTranslatedLanguage { return crew.speakLanguage }
        let line = lineToSpeak(
            crew: crew,
            direction: direction,
            english: english,
            spanish: spanish,
            fallback: fallback
        )
        let spanishLine = spanish.trimmingCharacters(in: .whitespacesAndNewlines)
        if !spanishLine.isEmpty && line.compare(spanishLine, options: .caseInsensitive) == .orderedSame {
            return "es"
        }
        return "en"
    }

    /// BCP-47 language Speak should use for the dock string.
    public static func speakLanguageForDirection(_ direction: SpanishTranslateDirection) -> String {
        direction.speakLanguage.hasPrefix("en") ? "en" : direction.speakLanguage
    }

    /// Pearl speaks the same ask in warm, convincing English. She does not scold and does not drop the request.
    public static func pearlWarmRewrite(_ raw: String) -> String {
        CrewDialectRewrite.rewrite(crew: .pearl, raw: raw)
    }

    /// Sloane speaks as a polished HR lead. Blunt or hostile English still leaves as meeting-speak.
    /// Jargon rotates. The original insult is not echoed.
    public static func sloaneCorporateRewrite(_ raw: String) -> String {
        CrewDialectRewrite.rewrite(crew: .sloaneMerritt, raw: raw)
    }

    public static func junieDialectRewrite(_ raw: String) -> String {
        CrewDialectRewrite.rewrite(crew: .juniePell, raw: raw)
    }

    public static func bodieDialectRewrite(_ raw: String) -> String {
        CrewDialectRewrite.rewrite(crew: .bodieHale, raw: raw)
    }

    /// Strips ElevenLabs laugh tags for anything a person reads or Apple speaks.
    public static func displayText(_ raw: String) -> String {
        CrewDialectRewrite.displayText(raw)
    }

    public static func titoDialectRewrite(_ raw: String) -> String {
        CrewDialectRewrite.rewrite(crew: .titoSolano, raw: raw)
    }

    /// Shown on the Deep South card. Same English words, different neural character.
    public static let deepSouthCardTitle = "Deep South"
    public static let deepSouthHelp =
        "English only. Speaks this English as Deep South — not California. Same words, not a rewrite. Copy Audio and Share Audio keep that clip."
    public static let deepSouthButtonTitle = "Speak Deep South"

    public static func statusHelp(direction: SpanishTranslateDirection) -> String {
        if direction.isAuto {
            return "Say or type English, Spanish, or Canadian French. Spanish or French comes out in English; English comes out in the partner language you pick. Apple Translation is the offline fallback."
        }
        if direction == .englishToFrench {
            return "English in → French out, in Montréal French, as Mathieu (professional) or Steve (vulgar). Apple Translation is the offline fallback."
        }
        if direction.listensInFrench {
            return "Canadian French in → English out. Clean or Jobsite. Apple Translation is the offline fallback."
        }
        if direction.listensInSpanish {
            return "Spanish in → English out. Clean or Jobsite. Apple Translation is the offline fallback."
        }
        return "English in → Spanish out. Clean or Jobsite. Hey! for attention. Apple Translation is the offline fallback."
    }

    public static func playbackHelp(direction: SpanishTranslateDirection) -> String {
        if direction.isAuto {
            return "Speak plays the translated line in the language that came out. Cloud TTS first; Apple voice if that fails."
        }
        if direction.listensInOtherLanguage {
            return "Speak plays English audio. Cloud TTS first; Apple voice if that fails."
        }
        if direction == .englishToFrench {
            return "Speak plays French audio. Cloud TTS first; Apple voice if that fails."
        }
        return "Speak plays Spanish audio. Cloud TTS first; Apple voice if that fails."
    }

    public static func quickLinesHelp(direction: SpanishTranslateDirection) -> String {
        if direction.isAuto {
            return "Tap a chip to test Auto-detect: English, Spanish, and Québécois lines run Beckify AI translate + speak."
        }
        if direction == .englishToFrench {
            return "Tap a chip to fill English and run Beckify AI translate + French speak."
        }
        if direction.listensInFrench {
            return "Tap a chip to fill French and run Beckify AI translate + English speak on the selected mode."
        }
        if direction.listensInSpanish {
            return "Tap a chip to fill Spanish and run Beckify AI translate + English speak on the selected mode."
        }
        return "Tap a chip to fill English and run Beckify AI translate + speak on the selected mode."
    }

    public static func typedPlaceholder(direction: SpanishTranslateDirection) -> String {
        switch direction {
        case .auto: return "Or type English, Spanish, or French here"
        case .spanishToEnglish: return "Or type Spanish here"
        case .frenchToEnglish: return "Or type French here"
        default: return "Or type English here"
        }
    }

    /// Pick the best language code from an installed-voice list.
    public static func bestSpanishVoiceLanguage(from languages: [String]) -> String? {
        let ranked = languages
            .map { ($0, spanishVoiceScore(language: $0)) }
            .filter { $0.1 >= 0 }
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                return lhs.0 < rhs.0
            }
        return ranked.first?.0
    }


    public static func neuralVoiceNote(
        model: String = "gpt-4o-mini-tts",
        voice: String = "",
        voiceMode: SpanishVoiceMode = .jobsite,
        language: String = "es",
        delivery: String? = nil,
        crew: CrewTalkMember? = nil
    ) -> String {
        if let crew {
            let shown = model.trimmingCharacters(in: .whitespacesAndNewlines)
            let modelLabel = shown.isEmpty ? CrewTalkMember.speakModel : shown
            return "Neural TTS · \(crew.displayName) · \(modelLabel) · max speaker volume"
        }
        let m = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let v = voice.trimmingCharacters(in: .whitespacesAndNewlines)
        let foldedDelivery = (delivery ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        if foldedDelivery == "deepsouth" {
            let voiceLabel = v.isEmpty ? deepSouthSpeakVoice : v
            let modelLabel = m.isEmpty ? "gpt-4o-mini-tts" : m
            return "Neural TTS · \(voiceLabel) · \(modelLabel) · Deep South · max speaker volume"
        }
        let fallbackVoice = voiceMode.defaultSpeakVoice(language: language)
        let label = [v.isEmpty ? fallbackVoice : v, m.isEmpty ? "gpt-4o-mini-tts" : m].joined(separator: " · ")
        let register = voiceMode == .clean ? "Clean" : "Jobsite"
        let folded = normalizeLocaleID(language)
        let accent: String
        if localePrimary(folded) == "en" {
            accent = voiceMode == .jobsite ? " · California, loud" : " · California"
        } else {
            accent = voiceMode == .jobsite ? " · gravelly, weathered tradesman" : ""
        }
        return "Neural TTS · \(label) · \(register)\(accent) · max speaker volume"
    }

    /// Legacy alias — prefer `statusPreparingVoice` / `stillPreparingVoiceStatus(elapsedSeconds:)`.
    public static let preparingAudioStatus = statusPreparingVoice

    /// Distinct turn phases for Spanish Translator chrome (PR1 visible states).
    public static let statusReady = "Ready"
    public static let statusListening = "Listening"
    public static let statusListeningSpanish = "Listening · Spanish"
    public static let statusListeningFrench = "Listening · French"
    public static let statusListeningAuto = "Listening · Auto-detect"
    public static let statusTranscribing = "Transcribing"
    public static let statusTranscribeFailed = "Transcription failed"
    /// Auto-detect clips stop here so the upload stays far under the server's 4 MB cap.
    public static let autoRecordMaxSeconds = 60
    /// A clip smaller than this is silence or a mis-tap, not speech.
    public static let autoRecordMinBytes = 1_500
    public static let autoTranscribeRetryHint = " Tap Record to try again, or type the line."
    public static let statusFinishingTranscript = "Finishing transcript"
    public static let statusTranslating = "Translating"
    public static let statusPreparingVoice = "Preparing voice…"
    public static let statusPlaying = "Playing"
    public static let statusCancelled = "Cancelled"
    public static let statusFailed = "Failed"
    public static let cancelActionTitle = "Cancel"
    public static let stopActionTitle = "Stop"
    public static let speakNowDeviceVoiceTitle = "Speak now with device voice"

    /// After ~3s of voice prep, show elapsed seconds (no fake %).
    public static let preparingVoiceLongThresholdSeconds = 3

    public static func stillPreparingVoiceStatus(elapsedSeconds: Int) -> String {
        let secs = max(0, elapsedSeconds)
        return "Still preparing your voice… \(secs)s"
    }

    public static func preparingVoiceStatus(elapsedSeconds: Int) -> String {
        if elapsedSeconds >= preparingVoiceLongThresholdSeconds {
            return stillPreparingVoiceStatus(elapsedSeconds: elapsedSeconds)
        }
        return statusPreparingVoice
    }

    public static func voiceFallbackNote(
        selectedLanguage: String?,
        genderLabel: String? = nil,
        voiceName: String? = nil
    ) -> String {
        let lang = (selectedLanguage ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if lang.isEmpty {
            return "No Spanish system voice found for Apple fallback. Install a Spanish voice in Settings → Accessibility → Spoken Content → Voices. Prefers neural crew speech from api.beckify.com/api/speak."
        }
        let gender = (genderLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let name = (voiceName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let who = name.isEmpty ? lang : "\(name) (\(lang))"
        let sex: String
        if gender == "male" {
            sex = "male"
        } else if gender == "female" {
            sex = "female (no male Spanish voice installed — add a male es-US/es-MX voice in Spoken Content for the jobsite vibe)"
        } else {
            sex = "system"
        }
        let folded = lang.lowercased()
        let localeNote: String
        if folded.hasPrefix("es-us") {
            localeNote = "es-US"
        } else if folded.hasPrefix("es-mx") {
            localeNote = "es-MX"
        } else if folded.hasPrefix("es-es") {
            localeNote = "es-ES — prefer es-US or es-MX if available"
        } else {
            localeNote = "closest Spanish"
        }
        return "Apple fallback: \(who), \(sex), \(localeNote). Prefers neural crew speech from api.beckify.com when reachable; this note is the on-device fallback path."
    }

    // MARK: - Internals

    private static func stringValue(_ raw: Any?) -> String? {
        guard let raw, !(raw is NSNull) else { return nil }
        if let s = raw as? String {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        if let n = raw as? NSNumber { return n.stringValue }
        return nil
    }

    private static func firstNonEmpty(_ values: String?...) -> String {
        for value in values {
            let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return ""
    }
}
