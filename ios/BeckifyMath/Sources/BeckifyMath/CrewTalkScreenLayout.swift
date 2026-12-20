import Foundation

/// Pure layout rules for the Crew Talk screen (#321). The SwiftUI view reads these so the
/// pinned header stays short on compact phones and with the keyboard up, and so UI test ids stay stable.
public enum CrewTalkScreenLayout {
    /// Below this available height (points above the tab bar) the header drops the blurb and shrinks the sprite.
    public static let compactHeaderBelowHeight: Double = 640
    /// Below this height with the keyboard up, the helper chip row hides too so the answer and composer keep room.
    public static let hideChipsWithKeyboardBelowHeight: Double = 560

    /// Header goes compact with the keyboard up, at accessibility text sizes, or on a short screen.
    public static func headerIsCompact(keyboardUp: Bool, accessibilityTextSize: Bool, availableHeight: Double) -> Bool {
        keyboardUp || accessibilityTextSize || availableHeight < compactHeaderBelowHeight
    }

    /// The helper chips stay visible except while typing on a very short screen; the picked helper's name still shows.
    public static func showsHelperChips(keyboardUp: Bool, availableHeight: Double) -> Bool {
        !(keyboardUp && availableHeight < hideChipsWithKeyboardBelowHeight)
    }

    /// Quick Lines use two columns normally and one column at accessibility text sizes, so long Spanish lines are not clipped.
    public static func quickLineColumns(accessibilityTextSize: Bool) -> Int {
        accessibilityTextSize ? 1 : 2
    }

    /// Line limit for a Quick Line chip label. Generous at accessibility sizes so labels wrap instead of truncating.
    public static func quickLineLineLimit(accessibilityTextSize: Bool) -> Int {
        accessibilityTextSize ? 4 : 2
    }

    /// The Hey! attention button is English → Spanish/French only; Spanish or French → English shows `reverseAttentionHelp` instead.
    /// Auto-detect keeps Hey!: it is English, so it comes out in the partner language.
    public static func showsAttentionButton(direction: SpanishTranslateDirection) -> Bool {
        switch direction {
        case .auto, .englishToSpanish, .englishToFrench: return true
        case .spanishToEnglish, .frenchToEnglish: return false
        }
    }
}

/// Stable accessibility identifiers for Crew Talk UI tests. Existing ids keep their exact strings.
public enum CrewTalkAccessibilityID {
    public static let record = "spanishTranslator.record"
    public static let composer = "spanishTranslator.composer"
    public static let answer = "spanishTranslator.answer"
    public static let conversation = "spanishTranslator.conversation"
    public static let direction = "spanishTranslator.direction"
    public static let detectedDirection = "spanishTranslator.detectedDirection"
    public static let partnerLanguage = "spanishTranslator.partnerLanguage"
    public static let crewRow = "spanishTranslator.crew"
    public static let attention = "spanishTranslator.attention"
    public static let reverseAttentionHelp = "spanishTranslator.attentionHelp"
    public static let header = "spanishTranslator.header"
    public static let helperName = "spanishTranslator.helperName"
    public static let voiceMode = "spanishTranslator.voiceMode"

    public static func quickPhrase(_ index: Int) -> String {
        "spanishTranslator.quickPhrase.\(index)"
    }

    /// One chip per helper, keyed by the stable enum raw value (not the display name, which can change).
    public static func crewChip(_ member: CrewTalkMember) -> String {
        "spanishTranslator.crew.\(member.rawValue)"
    }
}
