import XCTest
@testable import BeckifyMath

final class CrewTalkConversationTests: XCTestCase {
    override func setUp() {
        super.setUp()
        // These tests pin exact Tito templates; TitoVoiceVarietyTests covers the variety layer.
        TitoVoiceVariety.isEnabled = false
    }

    override func tearDown() {
        TitoVoiceVariety.isEnabled = true
        super.tearDown()
    }

    func testRostersFollowTheListenersLanguage() {
        XCTAssertEqual(Set(CrewTalkConversationLanguage.spanish.roster), [.titoSolano, .lupitaReyes, .humbertoArismendi])
        XCTAssertEqual(
            Set(CrewTalkConversationLanguage.english.roster),
            [.bodieHale, .juniePell, .pearl, .sloaneMerritt, .humbertoArismendiEnglish, .dreLacey, .vernonCrandall, .reneBoudreaux, .darleneGuidry, .genZ, .millennial, .genX, .genAlpha]
        )
        for language in CrewTalkConversationLanguage.allCases {
            for crew in language.roster {
                XCTAssertEqual(crew.speakLanguage, language.rawValue, crew.rawValue)
            }
            XCTAssertTrue(language.roster.contains(language.defaultCrew))
        }
    }

    func testResolvedCrewSnapsToTheLanguage() {
        XCTAssertEqual(CrewTalkConversationLanguage.spanish.resolvedCrew(.pearl), .titoSolano)
        XCTAssertEqual(CrewTalkConversationLanguage.english.resolvedCrew(.titoSolano), .bodieHale)
        XCTAssertEqual(CrewTalkConversationLanguage.spanish.resolvedCrew(.lupitaReyes), .lupitaReyes)
        XCTAssertEqual(CrewTalkConversationLanguage.english.resolvedCrew(nil), .bodieHale)
    }

    func testParseAndDirection() {
        XCTAssertEqual(CrewTalkConversationLanguage.parse("en-US"), .english)
        XCTAssertEqual(CrewTalkConversationLanguage.parse("ES_mx"), .spanish)
        XCTAssertNil(CrewTalkConversationLanguage.parse("ja"))
        XCTAssertNil(CrewTalkConversationLanguage.parse(nil))
        XCTAssertEqual(CrewTalkConversationLanguage.parse("fr-CA"), .french)
        XCTAssertEqual(CrewTalkConversationLanguage.parse("FR_ca"), .french)
        XCTAssertEqual(CrewTalkConversationLanguage.english.speechDirection, .englishToSpanish)
        XCTAssertEqual(CrewTalkConversationLanguage.spanish.speechDirection, .spanishToEnglish)
        XCTAssertEqual(CrewTalkConversationLanguage.french.speechDirection, .frenchToEnglish)
    }

    func testLinesAreNeverEmptyForARealTranslation() {
        for crew in CrewTalkConversationLanguage.spanish.roster {
            let lines = CrewTalkConversation.lines(
                sourceText: "Kill the power.",
                translation: "Corta la corriente.",
                from: .english,
                to: .spanish,
                listenerCrew: crew
            )
            XCTAssertFalse(lines.display.isEmpty, crew.rawValue)
            XCTAssertFalse(lines.speak.isEmpty, crew.rawValue)
            XCTAssertLessThanOrEqual(lines.speak.count, SpanishTranslatorAPI.maxSpeakCharacters)
        }
        for crew in CrewTalkConversationLanguage.english.roster {
            let lines = CrewTalkConversation.lines(
                sourceText: "Corta la corriente.",
                translation: "Kill the power.",
                from: .spanish,
                to: .english,
                listenerCrew: crew
            )
            XCTAssertFalse(lines.display.isEmpty, crew.rawValue)
            XCTAssertFalse(lines.speak.isEmpty, crew.rawValue)
        }
    }

    func testWrongLanguageCrewIsCorrectedNotSpoken() {
        // Pearl speaks English. A Spanish listener must never get her voice.
        let lines = CrewTalkConversation.lines(
            sourceText: "Where is the breaker?",
            translation: "¿Dónde está el breaker?",
            from: .english,
            to: .spanish,
            listenerCrew: .pearl
        )
        XCTAssertFalse(lines.speak.isEmpty)
    }

    func testLocalConversationTurnsAndSeats() {
        var talk = CrewTalkLocalConversation()
        XCTAssertEqual(talk.speaker.language, .english)
        XCTAssertEqual(talk.listener.language, .spanish)
        XCTAssertEqual(talk.listener.crew, .titoSolano)
        XCTAssertEqual(talk.speaker.crew, .bodieHale)

        XCTAssertTrue(talk.setCrew(.lupitaReyes, forSeat: 1))
        XCTAssertFalse(talk.setCrew(.pearl, forSeat: 1), "English character on the Spanish seat")
        XCTAssertFalse(talk.setCrew(.titoSolano, forSeat: 0), "Spanish character on the English seat")
        XCTAssertFalse(talk.setCrew(.pearl, forSeat: 5))
        XCTAssertEqual(talk.seats[1].crew, .lupitaReyes)

        talk.passTurn()
        XCTAssertEqual(talk.speaker.language, .spanish)
        XCTAssertEqual(talk.listener.language, .english)
        talk.passTurn()
        XCTAssertEqual(talk.speaker.language, .english)
        talk.giveTurn(to: 1)
        XCTAssertEqual(talk.speakerIndex, 1)
        talk.giveTurn(to: 9)
        XCTAssertEqual(talk.speakerIndex, 1)
    }

    func testRostersIncludeFrenchListener() {
        XCTAssertEqual(CrewTalkConversationLanguage.french.roster, [.mathieuTremblay, .steveGagnon])
        XCTAssertEqual(CrewTalkConversationLanguage.french.defaultCrew, .mathieuTremblay)
        XCTAssertEqual(CrewTalkConversationLanguage.french.roster, CrewTalkMember.roster(for: .englishToFrench))
        XCTAssertEqual(CrewTalkConversationLanguage.english.roster, CrewTalkMember.roster(for: .spanishToEnglish))
        XCTAssertEqual(CrewTalkConversationLanguage.english.roster, CrewTalkMember.roster(for: .frenchToEnglish))
        XCTAssertEqual(CrewTalkConversationLanguage.spanish.roster, CrewTalkMember.roster(for: .englishToSpanish))
        XCTAssertEqual(CrewTalkConversationLanguage.french.resolvedCrew(.titoSolano), .mathieuTremblay)
        XCTAssertEqual(CrewTalkConversationLanguage.french.resolvedCrew(.steveGagnon), .steveGagnon)
    }

    func testPairDirections() {
        typealias L = CrewTalkConversationLanguage
        XCTAssertEqual(L.direction(from: .english, to: .spanish), .englishToSpanish)
        XCTAssertEqual(L.direction(from: .spanish, to: .english), .spanishToEnglish)
        XCTAssertEqual(L.direction(from: .english, to: .french), .englishToFrench)
        XCTAssertEqual(L.direction(from: .french, to: .english), .frenchToEnglish)
        // No direct server route for es <-> fr, and none for the same language.
        XCTAssertNil(L.direction(from: .spanish, to: .french))
        XCTAssertNil(L.direction(from: .french, to: .spanish))
        for language in L.allCases {
            XCTAssertNil(L.direction(from: language, to: language))
            XCTAssertNil(L.route(from: language, to: language))
        }
    }

    func testRoutesPivotThroughEnglishForSpanishFrench() {
        typealias L = CrewTalkConversationLanguage
        XCTAssertEqual(L.route(from: .english, to: .french)?.steps, [.englishToFrench])
        XCTAssertEqual(L.route(from: .french, to: .english)?.steps, [.frenchToEnglish])
        XCTAssertEqual(L.route(from: .spanish, to: .french)?.steps, [.spanishToEnglish, .englishToFrench])
        XCTAssertEqual(L.route(from: .french, to: .spanish)?.steps, [.frenchToEnglish, .englishToSpanish])
        XCTAssertTrue(L.route(from: .spanish, to: .french)?.isViaEnglish == true)
        XCTAssertFalse(L.route(from: .english, to: .spanish)?.isViaEnglish == true)
        // Every hop is a direction the server supports.
        let supported: Set<SpanishTranslateDirection> = [.englishToSpanish, .spanishToEnglish, .englishToFrench, .frenchToEnglish]
        for speaker in L.allCases {
            for listener in L.allCases where speaker != listener {
                let steps = L.route(from: speaker, to: listener)?.steps ?? []
                XCTAssertFalse(steps.isEmpty)
                XCTAssertTrue(steps.allSatisfy(supported.contains))
                XCTAssertEqual(steps.first?.sourceLanguage, speaker.rawValue)
                XCTAssertEqual(steps.last?.targetLanguage, listener.rawValue)
            }
        }
    }

    func testFrenchListenerHearsFrenchFromEnglishSpeaker() {
        for crew in CrewTalkConversationLanguage.french.roster {
            let lines = CrewTalkConversation.lines(
                sourceText: "Kill the power.",
                translation: "Coupe le courant.",
                from: .english,
                to: .french,
                listenerCrew: crew
            )
            XCTAssertEqual(lines.display, "Coupe le courant.", crew.rawValue)
            XCTAssertEqual(lines.speak, "Coupe le courant.", crew.rawValue)
        }
    }

    func testEnglishListenerHearsEnglishFromFrenchSpeaker() {
        let lines = CrewTalkConversation.lines(
            sourceText: "Coupe le courant.",
            translation: "Kill the power.",
            from: .french,
            to: .english,
            listenerCrew: .bodieHale
        )
        XCTAssertFalse(lines.speak.isEmpty)
        XCTAssertFalse(lines.speak.contains("Coupe"))
        XCTAssertFalse(lines.display.contains("Coupe"))
    }

    func testSpanishToFrenchLineIsFrenchWithFrenchCharacter() {
        for crew in CrewTalkConversationLanguage.french.roster {
            let lines = CrewTalkConversation.lines(
                sourceText: "Corta la corriente.",
                translation: "Coupe le courant.",
                englishPivot: "Kill the power.",
                from: .spanish,
                to: .french,
                listenerCrew: crew
            )
            XCTAssertEqual(lines.display, "Coupe le courant.", crew.rawValue)
            XCTAssertEqual(lines.speak, "Coupe le courant.", crew.rawValue)
        }
        // A Spanish character handed to a French listener snaps to the French default.
        let snapped = CrewTalkConversation.lines(
            sourceText: "Corta la corriente.",
            translation: "Coupe le courant.",
            englishPivot: "Kill the power.",
            from: .spanish,
            to: .french,
            listenerCrew: .titoSolano
        )
        XCTAssertEqual(snapped.speak, "Coupe le courant.")
    }

    func testFrenchToSpanishLineIsSpanishWithSpanishCharacter() {
        for crew in CrewTalkConversationLanguage.spanish.roster {
            let lines = CrewTalkConversation.lines(
                sourceText: "Coupe le courant.",
                translation: "Corta la corriente.",
                englishPivot: "Kill the power.",
                from: .french,
                to: .spanish,
                listenerCrew: crew
            )
            XCTAssertFalse(lines.display.isEmpty, crew.rawValue)
            XCTAssertFalse(lines.speak.isEmpty, crew.rawValue)
            XCTAssertFalse(lines.speak.contains("Coupe"), crew.rawValue)
            XCTAssertFalse(lines.speak.contains("Kill"), crew.rawValue)
        }
    }

    func testPivotMissingStillSpeaksTheTranslation() {
        let lines = CrewTalkConversation.lines(
            sourceText: "Coupe le courant.",
            translation: "Corta la corriente.",
            from: .french,
            to: .spanish,
            listenerCrew: .titoSolano
        )
        XCTAssertFalse(lines.speak.isEmpty)
        XCTAssertFalse(lines.speak.contains("Coupe"))
    }

    func testLocalConversationFrenchSeats() {
        var talk = CrewTalkLocalConversation()
        XCTAssertEqual(talk.seats.map(\.language), [.english, .spanish])

        // Seat 1 to French: no clash, seat 0 stays English.
        XCTAssertTrue(talk.setLanguage(.french, forSeat: 1))
        XCTAssertEqual(talk.seats.map(\.language), [.english, .french])
        XCTAssertEqual(talk.seats[1].crew, .mathieuTremblay)
        XCTAssertTrue(talk.setCrew(.steveGagnon, forSeat: 1))
        XCTAssertFalse(talk.setCrew(.titoSolano, forSeat: 1))

        // Seat 0 to French: seats swap so they never share a language.
        XCTAssertTrue(talk.setLanguage(.french, forSeat: 0))
        XCTAssertEqual(talk.seats.map(\.language), [.french, .english])
        XCTAssertEqual(talk.seats[0].crew, .mathieuTremblay)
        XCTAssertEqual(talk.seats[1].crew, .bodieHale)

        XCTAssertTrue(talk.setLanguage(.spanish, forSeat: 0))
        XCTAssertEqual(talk.seats.map(\.language), [.spanish, .english])
        XCTAssertFalse(talk.setLanguage(.english, forSeat: 4))

        // Never two of the same language, whatever the order of picks.
        for first in CrewTalkConversationLanguage.allCases {
            for second in CrewTalkConversationLanguage.allCases {
                var next = CrewTalkLocalConversation()
                next.setLanguage(first, forSeat: 0)
                next.setLanguage(second, forSeat: 1)
                XCTAssertNotEqual(next.seats[0].language, next.seats[1].language)
                XCTAssertEqual(next.seats[1].language, second)
                for seat in next.seats { XCTAssertTrue(seat.language.roster.contains(seat.crew)) }
            }
        }

        // The listener's language drives the route.
        var spanishFrench = CrewTalkLocalConversation()
        spanishFrench.setLanguage(.french, forSeat: 0)
        XCTAssertEqual(spanishFrench.speaker.language, .french)
        XCTAssertEqual(spanishFrench.listener.language, .spanish)
        XCTAssertEqual(spanishFrench.speaker.language.route(to: spanishFrench.listener.language)?.steps, [.frenchToEnglish, .englishToSpanish])

        // Restart keeps seats, returns the turn to seat 0.
        spanishFrench.passTurn()
        XCTAssertEqual(spanishFrench.restarted.speakerIndex, 0)
        XCTAssertEqual(spanishFrench.restarted.seats, spanishFrench.seats)
    }

    func testLocalConversationInitRejectsSharedLanguage() {
        let talk = CrewTalkLocalConversation(
            first: CrewTalkSeat(language: .french),
            second: CrewTalkSeat(language: .french)
        )
        XCTAssertNotEqual(talk.seats[0].language, talk.seats[1].language)
    }

    func testRoomEventsAcceptFrench() {
        XCTAssertEqual(
            CrewTalkRoomEvent.parse(sseLine: #"data: {"t":"ready","partnerLanguage":"fr","partnerOnline":true}"#),
            .ready(partnerLanguage: .french, partnerOnline: true)
        )
        XCTAssertEqual(
            CrewTalkRoomEvent.parse(sseLine: #"data: {"t":"peer","language":"fr-CA","online":true}"#),
            .peer(language: .french, online: true)
        )
        XCTAssertEqual(
            CrewTalkRoomEvent.parse(sseLine: #"data: {"t":"message","id":"x","language":"fr","text":"Salut"}"#),
            .message(id: "x", language: .french, text: "Salut")
        )
    }

    func testRoomCodes() {
        XCTAssertEqual(CrewTalkRoomCode.normalize(" ab-c 123 "), "ABC123")
        XCTAssertTrue(CrewTalkRoomCode.isComplete("abc 123"))
        XCTAssertFalse(CrewTalkRoomCode.isComplete("abc12"))
    }

    func testRoomEventParsing() {
        XCTAssertEqual(
            CrewTalkRoomEvent.parse(sseLine: #"data: {"t":"ready","partnerLanguage":"en","partnerOnline":true}"#),
            .ready(partnerLanguage: .english, partnerOnline: true)
        )
        XCTAssertEqual(
            CrewTalkRoomEvent.parse(sseLine: #"data: {"t":"ready","partnerLanguage":null,"partnerOnline":false}"#),
            .ready(partnerLanguage: nil, partnerOnline: false)
        )
        XCTAssertEqual(
            CrewTalkRoomEvent.parse(sseLine: #"data: {"t":"peer","language":"es","online":false}"#),
            .peer(language: .spanish, online: false)
        )
        XCTAssertEqual(
            CrewTalkRoomEvent.parse(sseLine: #"data: {"t":"message","id":"ab12","language":"en","text":"Hold this."}"#),
            .message(id: "ab12", language: .english, text: "Hold this.")
        )
        XCTAssertEqual(CrewTalkRoomEvent.parse(sseLine: #"data: {"t":"closed"}"#), .closed)

        XCTAssertNil(CrewTalkRoomEvent.parse(sseLine: ": ping"))
        XCTAssertNil(CrewTalkRoomEvent.parse(sseLine: ""))
        XCTAssertNil(CrewTalkRoomEvent.parse(sseLine: "data: not json"))
        XCTAssertNil(CrewTalkRoomEvent.parse(sseLine: #"data: {"t":"message","id":"x","language":"ja","text":"hi"}"#))
        XCTAssertNil(CrewTalkRoomEvent.parse(sseLine: #"data: {"t":"message","id":"x","language":"en","text":"  "}"#))
        XCTAssertNil(CrewTalkRoomEvent.parse(sseLine: #"data: {"t":"unknown"}"#))
    }

    func testRoomRequestBodies() throws {
        let create = try JSONSerialization.jsonObject(with: CrewTalkRoomAPI.languageBody(.spanish)) as? [String: String]
        XCTAssertEqual(create, ["language": "es"])
        XCTAssertEqual(CrewTalkRoomAPI.path(code: "ab-c123", action: "join"), "/api/rooms/ABC123/join")
        let message = try JSONSerialization.jsonObject(
            with: CrewTalkRoomAPI.messageBody(pid: "p1", text: "  hola  ")
        ) as? [String: String]
        XCTAssertEqual(message, ["pid": "p1", "text": "hola"])
    }
}
