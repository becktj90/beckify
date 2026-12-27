import Foundation

/// The one-time question Crew Talk asks before words or voice leave the phone.
/// Nothing is sent until the answer is yes. The answer can be changed in Settings and in
/// Crew Talk’s Advanced card.
public enum CrewTalkOnlineConsent: String, CaseIterable, Sendable {
    case notAsked = ""
    case allowed
    case declined

    public static let storageKey = "beckify.crewTalk.onlineTranslation"

    /// Anything unknown counts as not asked, so a bad value can never allow an upload.
    public static func parse(_ raw: String?) -> CrewTalkOnlineConsent {
        CrewTalkOnlineConsent(rawValue: raw ?? "") ?? .notAsked
    }

    public var allowsUpload: Bool { self == .allowed }
    public var needsQuestion: Bool { self == .notAsked }
}

extension CrewTalkOnlineConsent {
    public static let questionTitle = "Allow online translation?"
    public static let question =
        "Crew Talk sends the words you translate to Beckify’s server, api.beckify.com, which passes them to OpenAI to translate and to ElevenLabs to say out loud. In Auto-detect, a short recording of your voice goes to OpenAI to be written out. Beckify doesn’t keep any of it.\n\nIf you don’t allow this, Crew Talk uses Apple’s translation and voice instead. You can change this in Settings."
    public static let allowTitle = "Allow"
    public static let declineTitle = "Don’t Allow"

    /// Settings and Advanced switch.
    public static let switchTitle = "Online translation"
    public static let switchHelp =
        "On: your words go to api.beckify.com, then OpenAI and ElevenLabs. Off: Apple’s translation and the phone’s own voice."
    /// Shown when something can only work online and the answer was no.
    public static let neededMessage =
        "This needs online translation, which is off. Turn it on in Crew Talk’s Advanced card or in Settings."
    public static let conversationNeededMessage =
        "Conversation needs online translation. Start or join again to allow it, or use Crew Talk’s main screen."
}
