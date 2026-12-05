import XCTest
@testable import BeckifyMath

/// #321: Crew Talk polish rules that the SwiftUI view reads. Linux-safe; not a device or VoiceOver pass.
final class CrewTalkScreenLayoutTests: XCTestCase {
    func testHeaderCompactsWithKeyboardAccessibilitySizeOrShortScreen() {
        XCTAssertFalse(CrewTalkScreenLayout.headerIsCompact(keyboardUp: false, accessibilityTextSize: false, availableHeight: 760))
        XCTAssertTrue(CrewTalkScreenLayout.headerIsCompact(keyboardUp: true, accessibilityTextSize: false, availableHeight: 760))
        XCTAssertTrue(CrewTalkScreenLayout.headerIsCompact(keyboardUp: false, accessibilityTextSize: true, availableHeight: 760))
        // iPhone SE (3rd gen) / mini class heights above the tab bar land under the threshold.
        XCTAssertTrue(CrewTalkScreenLayout.headerIsCompact(keyboardUp: false, accessibilityTextSize: false, availableHeight: 554))
        XCTAssertTrue(CrewTalkScreenLayout.headerIsCompact(keyboardUp: false, accessibilityTextSize: false, availableHeight: 639))
    }

    func testChipRowOnlyHidesWhileTypingOnAVeryShortScreen() {
        XCTAssertTrue(CrewTalkScreenLayout.showsHelperChips(keyboardUp: false, availableHeight: 300))
        XCTAssertTrue(CrewTalkScreenLayout.showsHelperChips(keyboardUp: true, availableHeight: 700))
        XCTAssertFalse(CrewTalkScreenLayout.showsHelperChips(keyboardUp: true, availableHeight: 400))
    }

    func testQuickLinesGoSingleColumnAndWrapAtAccessibilitySizes() {
        XCTAssertEqual(CrewTalkScreenLayout.quickLineColumns(accessibilityTextSize: false), 2)
        XCTAssertEqual(CrewTalkScreenLayout.quickLineColumns(accessibilityTextSize: true), 1)
        XCTAssertGreaterThan(
            CrewTalkScreenLayout.quickLineLineLimit(accessibilityTextSize: true),
            CrewTalkScreenLayout.quickLineLineLimit(accessibilityTextSize: false)
        )
    }

    func testBothDirectionsHaveQuickLinesAndAnAttentionAffordance() {
        for direction in SpanishTranslateDirection.allCases {
            let lines = SpanishTranslatorAPI.quickPhrases(direction: direction)
            XCTAssertFalse(lines.isEmpty, "\(direction) needs Quick Lines")
            XCTAssertEqual(Set(lines).count, lines.count, "\(direction) Quick Lines must be unique")
            XCTAssertTrue(lines.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        }
        XCTAssertEqual(
            SpanishTranslatorAPI.quickPhrases(direction: .englishToSpanish).count,
            SpanishTranslatorAPI.quickPhrases(direction: .spanishToEnglish).count
        )
        XCTAssertTrue(CrewTalkScreenLayout.showsAttentionButton(direction: .englishToSpanish))
        XCTAssertFalse(CrewTalkScreenLayout.showsAttentionButton(direction: .spanishToEnglish))
        // Spanish → English replaces Hey! with a hint, so the slot is never silently empty.
        XCTAssertTrue(SpanishTranslatorAPI.reverseAttentionHelp.contains("Spanish"))
    }

    func testEveryRosterHelperHasAChipWithAStableUniqueID() {
        for direction in SpanishTranslateDirection.allCases {
            let roster = CrewTalkMember.roster(for: direction)
            XCTAssertFalse(roster.isEmpty)
            XCTAssertTrue(roster.contains(CrewTalkMember.defaultMember(for: direction)))
            let ids = roster.map(CrewTalkAccessibilityID.crewChip)
            XCTAssertEqual(Set(ids).count, ids.count, "chip ids must be unique for \(direction)")
            for member in roster {
                XCTAssertFalse(member.firstName.trimmingCharacters(in: .whitespaces).isEmpty)
                XCTAssertEqual(CrewTalkAccessibilityID.crewChip(member), "spanishTranslator.crew.\(member.rawValue)")
            }
        }
    }

    func testExistingIdentifiersKeepTheirExactStrings() {
        XCTAssertEqual(CrewTalkAccessibilityID.record, "spanishTranslator.record")
        XCTAssertEqual(CrewTalkAccessibilityID.composer, "spanishTranslator.composer")
        XCTAssertEqual(CrewTalkAccessibilityID.answer, "spanishTranslator.answer")
        XCTAssertEqual(CrewTalkAccessibilityID.conversation, "spanishTranslator.conversation")
        XCTAssertEqual(CrewTalkAccessibilityID.direction, "spanishTranslator.direction")
        XCTAssertEqual(CrewTalkAccessibilityID.crewRow, "spanishTranslator.crew")
        XCTAssertEqual(CrewTalkAccessibilityID.attention, "spanishTranslator.attention")
        XCTAssertEqual(CrewTalkAccessibilityID.quickPhrase(3), "spanishTranslator.quickPhrase.3")
    }
}
