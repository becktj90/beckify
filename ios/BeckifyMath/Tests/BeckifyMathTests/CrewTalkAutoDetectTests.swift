import XCTest
@testable import BeckifyMath

final class CrewTalkAutoDetectTests: XCTestCase {
    // MARK: Direction

    func testAutoDirectionBasics() {
        let auto = SpanishTranslateDirection.auto
        XCTAssertTrue(auto.isAuto)
        XCTAssertEqual(auto.compactLabel, "Auto")
        XCTAssertEqual(auto.uiLabel, "Auto-detect")
        XCTAssertEqual(auto.sourceLanguage, "auto")
        XCTAssertEqual(auto.targetLanguage, "auto")
        XCTAssertFalse(auto.listensInSpanish)
        XCTAssertFalse(auto.listensInFrench)
        XCTAssertFalse(auto.listensInOtherLanguage)
        XCTAssertTrue(SpanishTranslateDirection.allCases.contains(.auto))
        XCTAssertEqual(SpanishTranslateDirection.allCases.count, 5)
        XCTAssertEqual(SpanishTranslateDirection.allCases.filter(\.isAuto).count, 1)
        for way in SpanishTranslateDirection.allCases where way != .auto { XCTAssertFalse(way.isAuto) }
    }

    func testParseAliasesAndDefaultStaysEnglishToSpanish() {
        for raw in ["auto", "Auto", " auto-detect ", "autodetect", "AUTO_DETECT"] {
            XCTAssertEqual(SpanishTranslateDirection.parse(raw), .auto, raw)
        }
        XCTAssertEqual(SpanishTranslateDirection.parse(nil), .englishToSpanish)
        XCTAssertEqual(SpanishTranslateDirection.parse(""), .englishToSpanish)
        XCTAssertEqual(SpanishTranslateDirection.parse("nonsense"), .englishToSpanish)
        XCTAssertEqual(SpanishTranslateDirection.parse("fr-en"), .frenchToEnglish)
        XCTAssertEqual(SpanishTranslateDirection.parse(SpanishTranslateDirection.auto.rawValue), .auto)
    }

    func testResolvedDirection() {
        let auto = SpanishTranslateDirection.auto
        XCTAssertEqual(auto.resolvedDirection(detectedSource: "es", partnerLanguage: .french), .spanishToEnglish)
        XCTAssertEqual(auto.resolvedDirection(detectedSource: "fr", partnerLanguage: .spanish), .frenchToEnglish)
        XCTAssertEqual(auto.resolvedDirection(detectedSource: "fr-CA", partnerLanguage: .spanish), .frenchToEnglish)
        XCTAssertEqual(auto.resolvedDirection(detectedSource: "es_MX", partnerLanguage: .french), .spanishToEnglish)
        XCTAssertEqual(auto.resolvedDirection(detectedSource: "en", partnerLanguage: .spanish), .englishToSpanish)
        XCTAssertEqual(auto.resolvedDirection(detectedSource: "en", partnerLanguage: .french), .englishToFrench)
        XCTAssertEqual(auto.resolvedDirection(detectedSource: nil, partnerLanguage: .french), .englishToFrench)
        XCTAssertEqual(auto.resolvedDirection(detectedSource: "de", partnerLanguage: .spanish), .englishToSpanish)
        // Manual directions never change.
        XCTAssertEqual(SpanishTranslateDirection.frenchToEnglish.resolvedDirection(detectedSource: "es"), .frenchToEnglish)
        XCTAssertEqual(SpanishTranslateDirection.englishToSpanish.resolvedDirection(detectedSource: "fr", partnerLanguage: .french), .englishToSpanish)
    }

    func testDetectedLabelsAndParseResolved() {
        XCTAssertEqual(SpanishTranslateDirection.frenchToEnglish.compactDetectedLabel, "Detected: FR → EN")
        XCTAssertEqual(SpanishTranslateDirection.englishToFrench.compactDetectedLabel, "Detected: EN → FR")
        XCTAssertEqual(SpanishTranslateDirection.auto.compactDetectedLabel, "Auto")
        XCTAssertEqual(SpanishTranslateDirection.parseResolved("en-to-es"), .englishToSpanish)
        XCTAssertEqual(SpanishTranslateDirection.parseResolved("es-to-en"), .spanishToEnglish)
        XCTAssertEqual(SpanishTranslateDirection.parseResolved("en-to-fr"), .englishToFrench)
        XCTAssertEqual(SpanishTranslateDirection.parseResolved("fr-to-en"), .frenchToEnglish)
        XCTAssertNil(SpanishTranslateDirection.parseResolved("auto"))
        XCTAssertNil(SpanishTranslateDirection.parseResolved(nil))
        XCTAssertNil(SpanishTranslateDirection.parseResolved("ja-to-en"))
    }

    // MARK: Partner language

    func testPartnerLanguage() {
        XCTAssertEqual(CrewTalkPartnerLanguage.allCases, [.spanish, .french])
        XCTAssertEqual(CrewTalkPartnerLanguage.storageKey, "spanishTranslator.autoPartnerLanguage")
        XCTAssertEqual(CrewTalkPartnerLanguage.spanish.compactLabel, "ES")
        XCTAssertEqual(CrewTalkPartnerLanguage.french.compactLabel, "FR")
        XCTAssertEqual(CrewTalkPartnerLanguage.spanish.uiLabel, "Spanish")
        XCTAssertEqual(CrewTalkPartnerLanguage.french.uiLabel, "French")
        XCTAssertEqual(CrewTalkPartnerLanguage.spanish.englishDirection, .englishToSpanish)
        XCTAssertEqual(CrewTalkPartnerLanguage.french.englishDirection, .englishToFrench)
        XCTAssertEqual(CrewTalkPartnerLanguage.parse("fr-CA"), .french)
        XCTAssertEqual(CrewTalkPartnerLanguage.parse("FR"), .french)
        XCTAssertEqual(CrewTalkPartnerLanguage.parse("es-MX"), .spanish)
        XCTAssertEqual(CrewTalkPartnerLanguage.parse(nil), .spanish)
        XCTAssertEqual(CrewTalkPartnerLanguage.parse("klingon"), .spanish)
    }

    func testPartnerAutoSwitchesFromDetectedSource() {
        XCTAssertEqual(CrewTalkPartnerLanguage.fromDetectedSource("es"), .spanish)
        XCTAssertEqual(CrewTalkPartnerLanguage.fromDetectedSource("fr"), .french)
        XCTAssertEqual(CrewTalkPartnerLanguage.fromDetectedSource("fr_CA"), .french)
        XCTAssertNil(CrewTalkPartnerLanguage.fromDetectedSource("en"))
        XCTAssertNil(CrewTalkPartnerLanguage.fromDetectedSource(nil))
        var partner = CrewTalkPartnerLanguage.spanish
        for heard in ["fr", "en", "en", "es", "en"] {
            if let next = CrewTalkPartnerLanguage.fromDetectedSource(heard) { partner = next }
            let way = SpanishTranslateDirection.auto.resolvedDirection(detectedSource: heard, partnerLanguage: partner)
            if heard == "en" { XCTAssertEqual(way, partner.englishDirection) }
        }
        XCTAssertEqual(partner, .spanish)
    }

    // MARK: Per-language crew

    func testAutoRosterStateDefaultsAndRouting() {
        var roster = CrewTalkAutoRosterState()
        XCTAssertEqual(roster.english, .bodieHale)
        XCTAssertEqual(roster.spanish, .titoSolano)
        XCTAssertEqual(roster.french, .mathieuTremblay)
        roster.remember(.juniePell)
        roster.remember(.humbertoArismendi)
        roster.remember(.steveGagnon)
        XCTAssertEqual(roster.member(for: .spanishToEnglish), .juniePell)
        XCTAssertEqual(roster.member(for: .frenchToEnglish), .juniePell)
        XCTAssertEqual(roster.member(for: .englishToSpanish), .humbertoArismendi)
        XCTAssertEqual(roster.member(for: .englishToFrench), .steveGagnon)
        XCTAssertEqual(roster.member(for: .auto, partnerLanguage: .spanish), .humbertoArismendi)
        XCTAssertEqual(roster.member(for: .auto, partnerLanguage: .french), .steveGagnon)
        // Picking one language never disturbs the others.
        roster.remember(.pearl)
        XCTAssertEqual(roster.spanish, .humbertoArismendi)
        XCTAssertEqual(roster.french, .steveGagnon)
    }

    func testAutoRosterStateRejectsOffRosterPicks() {
        var roster = CrewTalkAutoRosterState()
        roster.remember(.steveGagnon, for: .englishToSpanish)
        XCTAssertEqual(roster.french, .mathieuTremblay)
        roster.remember(.lupitaReyes, for: .englishToSpanish)
        XCTAssertEqual(roster.spanish, .lupitaReyes)
        // Wrong-language members passed to init snap to that language's default.
        let bad = CrewTalkAutoRosterState(english: .titoSolano, spanish: .bodieHale, french: .pearl)
        XCTAssertEqual(bad, CrewTalkAutoRosterState())
        let parsed = CrewTalkAutoRosterState(englishRaw: "pearl", spanishRaw: "lupitaReyes", frenchRaw: "steveGagnon")
        XCTAssertEqual(parsed.english, .pearl)
        XCTAssertEqual(parsed.spanish, .lupitaReyes)
        XCTAssertEqual(parsed.french, .steveGagnon)
        XCTAssertEqual(CrewTalkAutoRosterState(englishRaw: nil, spanishRaw: nil, frenchRaw: nil), CrewTalkAutoRosterState())
    }

    func testResolvedCrewFromServer() {
        var roster = CrewTalkAutoRosterState()
        roster.remember(.pearl)
        XCTAssertEqual(roster.member(resolvedCrew: "juniePell", direction: .spanishToEnglish), .juniePell)
        XCTAssertEqual(roster.member(resolvedCrew: nil, direction: .frenchToEnglish), .pearl)
        XCTAssertEqual(roster.member(resolvedCrew: "steveGagnon", direction: .englishToFrench), .steveGagnon)
        // Server crew from the wrong language roster is ignored.
        XCTAssertEqual(roster.member(resolvedCrew: "steveGagnon", direction: .englishToSpanish), .titoSolano)
        // Humberto is one server id; the direction picks the English or Spanish case.
        XCTAssertEqual(roster.member(resolvedCrew: "humbertoArismendi", direction: .englishToSpanish), .humbertoArismendi)
        XCTAssertEqual(roster.member(resolvedCrew: "humbertoArismendi", direction: .spanishToEnglish), .humbertoArismendiEnglish)
    }

    func testRequestFieldsAndRosterForAuto() {
        var roster = CrewTalkAutoRosterState()
        roster.remember(.humbertoArismendiEnglish)
        let fields = roster.requestFields
        XCTAssertEqual(fields["englishCrew"], "humbertoArismendi")
        XCTAssertEqual(fields["spanishCrew"], "titoSolano")
        XCTAssertEqual(fields["frenchCrew"], "mathieuTremblay")
        XCTAssertEqual(CrewTalkMember.roster(for: .auto, partnerLanguage: .french), CrewTalkMember.roster(for: .englishToFrench))
        XCTAssertEqual(CrewTalkMember.roster(for: .auto, partnerLanguage: .spanish), CrewTalkMember.roster(for: .englishToSpanish))
        XCTAssertEqual(CrewTalkMember.roster(for: .spanishToEnglish, partnerLanguage: .french), CrewTalkMember.roster(for: .spanishToEnglish))
        XCTAssertEqual(CrewTalkMember.defaultMember(for: .auto), .titoSolano)
        XCTAssertEqual(CrewTalkAutoRosterState.outputLanguage(direction: .frenchToEnglish), "en")
        XCTAssertEqual(CrewTalkAutoRosterState.outputLanguage(direction: .auto, partnerLanguage: .french), "fr")
    }

    // MARK: Draft

    func testDraftBadge() {
        var draft = SpanishTranslationDraft(translation: "x")
        XCTAssertNil(draft.detectedDirectionBadge)
        XCTAssertFalse(draft.autoDetected)
        draft.autoDetected = true
        draft.resolvedDirection = .frenchToEnglish
        XCTAssertEqual(draft.detectedDirectionBadge, "Detected: FR → EN")
        draft.resolvedDirection = .spanishToEnglish
        XCTAssertEqual(draft.detectedDirectionBadge, "Detected: ES → EN")
        draft.resolvedDirection = .englishToSpanish
        XCTAssertEqual(draft.detectedDirectionBadge, "Detected: EN → ES")
        draft.resolvedDirection = .englishToFrench
        XCTAssertEqual(draft.detectedDirectionBadge, "Detected: EN → FR")
        // Falls back to source/target tags when the direction is missing.
        draft.resolvedDirection = nil
        draft.detectedSource = "fr"
        draft.targetLanguage = "en"
        XCTAssertEqual(draft.detectedDirectionBadge, "Detected: FR → EN")
        draft.detectedSource = "de"
        XCTAssertNil(draft.detectedDirectionBadge)
        // Manual result never shows a badge even with a direction set.
        draft.autoDetected = false
        draft.resolvedDirection = .frenchToEnglish
        XCTAssertNil(draft.detectedDirectionBadge)
    }

    func testNormalizeDraftDecodesAutoFields() {
        let payload: [String: Any] = [
            "translation": "Where's the breaker?",
            "sourceText": "Où est le breaker?",
            "sourceLanguage": "fr",
            "targetLanguage": "en",
            "detectedSource": "fr",
            "resolvedDirection": "fr-to-en",
            "autoDetected": true,
            "resolvedCrew": "juniePell",
            "personaCrew": "juniePell",
            "personaLine": "line",
        ]
        let draft = SpanishTranslatorAPI.normalizeDraft(payload)
        XCTAssertEqual(draft?.detectedSource, "fr")
        XCTAssertEqual(draft?.resolvedDirection, .frenchToEnglish)
        XCTAssertEqual(draft?.autoDetected, true)
        XCTAssertEqual(draft?.resolvedCrew, "juniePell")
        XCTAssertEqual(draft?.detectedDirectionBadge, "Detected: FR → EN")

        let manual = SpanishTranslatorAPI.normalizeDraft(["translation": "hola", "sourceLanguage": "en", "targetLanguage": "es"])
        XCTAssertFalse(manual?.autoDetected ?? true)
        XCTAssertNil(manual?.resolvedDirection)
        XCTAssertNil(manual?.detectedDirectionBadge)

        let jsonString = "{\"translation\":\"hola\",\"detectedSource\":\"en\",\"resolvedDirection\":\"en-to-es\",\"targetLanguage\":\"es\"}"
        let fromString = SpanishTranslatorAPI.normalizeDraft(jsonString)
        XCTAssertEqual(fromString?.autoDetected, true, "a detectedSource implies Auto even without the flag")
        XCTAssertEqual(fromString?.detectedDirectionBadge, "Detected: EN → ES")
    }

    // MARK: Request JSON

    private func object(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testAutoTranslateRequestJSON() throws {
        let data = try SpanishTranslatorAPI.requestJSON(
            text: "Où est le breaker?",
            sourceLanguage: SpanishTranslateDirection.auto.sourceLanguage,
            targetLanguage: SpanishTranslateDirection.auto.targetLanguage,
            voiceMode: .jobsite,
            partnerLanguage: .french,
            englishCrew: .juniePell,
            spanishCrew: .humbertoArismendi,
            frenchCrew: .steveGagnon
        )
        let obj = try object(data)
        XCTAssertEqual(obj["sourceLanguage"] as? String, "auto")
        XCTAssertEqual(obj["partnerLanguage"] as? String, "fr")
        XCTAssertEqual(obj["englishCrew"] as? String, "juniePell")
        XCTAssertEqual(obj["spanishCrew"] as? String, "humbertoArismendi")
        XCTAssertEqual(obj["frenchCrew"] as? String, "steveGagnon")
        XCTAssertNil(obj["crew"])
        XCTAssertEqual(obj["text"] as? String, "Où est le breaker?")
    }

    func testAutoRequestDefaultsPartnerAndDropsWrongLanguageCrew() throws {
        let obj = try object(try SpanishTranslatorAPI.requestJSON(
            text: "Hi", sourceLanguage: "auto", targetLanguage: "auto",
            englishCrew: .titoSolano, spanishCrew: .bodieHale, frenchCrew: .pearl
        ))
        XCTAssertEqual(obj["partnerLanguage"] as? String, "es")
        XCTAssertNil(obj["englishCrew"])
        XCTAssertNil(obj["spanishCrew"])
        XCTAssertNil(obj["frenchCrew"])
        let humberto = try object(try SpanishTranslatorAPI.requestJSON(
            text: "Hi", sourceLanguage: "auto", targetLanguage: "auto", englishCrew: .humbertoArismendiEnglish
        ))
        XCTAssertEqual(humberto["englishCrew"] as? String, "humbertoArismendi")
    }

    func testManualRequestsAreUnchanged() throws {
        let obj = try object(try SpanishTranslatorAPI.requestJSON(
            text: "Where's the panel?", sourceLanguage: "en", targetLanguage: "fr", crew: .steveGagnon,
            partnerLanguage: .french, englishCrew: .pearl, spanishCrew: .titoSolano, frenchCrew: .mathieuTremblay
        ))
        XCTAssertEqual(obj["crew"] as? String, "steveGagnon")
        XCTAssertNil(obj["partnerLanguage"])
        XCTAssertNil(obj["englishCrew"])
        XCTAssertEqual(obj["sourceLanguage"] as? String, "en")
        let legacy = SpanishTranslatorAPI.requestBody(text: "x")
        XCTAssertEqual(legacy["sourceLanguage"] as? String, "en")
        XCTAssertEqual(legacy["targetLanguage"] as? String, "es")
        XCTAssertNil(legacy["partnerLanguage"])
    }

    // MARK: Transcribe

    func testTranscribeURLAndRequest() throws {
        XCTAssertEqual(SpanishTranslatorAPI.transcribePath, "/api/translate/transcribe")
        XCTAssertEqual(SpanishTranslatorAPI.transcribeURL(customEndpoint: nil)?.absoluteString, "https://api.beckify.com/api/translate/transcribe")
        XCTAssertEqual(
            SpanishTranslatorAPI.transcribeURL(customEndpoint: "https://proxy.example.com/api/translate")?.absoluteString,
            "https://proxy.example.com/api/translate/transcribe"
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.transcribeURL(customEndpoint: "https://proxy.example.com/api/translate?key=abc")?.absoluteString,
            "https://proxy.example.com/api/translate/transcribe?key=abc"
        )
        // Non-HTTPS or unrelated custom endpoints fall back to the default host without leaking custom tokens.
        XCTAssertEqual(SpanishTranslatorAPI.transcribeURL(customEndpoint: "http://insecure.example/api/translate")?.absoluteString, "https://api.beckify.com/api/translate/transcribe")
        let fallbackURL = try XCTUnwrap(SpanishTranslatorAPI.transcribeURL(customEndpoint: "https://proxy.example.com/custom"))
        XCTAssertEqual(fallbackURL.absoluteString, "https://api.beckify.com/api/translate/transcribe")
        XCTAssertEqual(SpanishTranslatorAPI.authorizationToken(for: fallbackURL, customEndpoint: "https://proxy.example.com/custom", token: "secret"), "")
        let proxyURL = try XCTUnwrap(SpanishTranslatorAPI.transcribeURL(customEndpoint: "https://proxy.example.com/api/translate?key=abc"))
        XCTAssertEqual(SpanishTranslatorAPI.authorizationToken(for: proxyURL, customEndpoint: "https://proxy.example.com/api/translate?key=abc", token: "secret"), "secret")
        let obj = try object(try SpanishTranslatorAPI.transcribeRequestJSON(audioBase64: "QUJD"))
        XCTAssertEqual(obj["audioBase64"] as? String, "QUJD")
        XCTAssertEqual(obj["mimeType"] as? String, "audio/m4a")
        XCTAssertEqual(obj["filename"] as? String, "crewtalk.m4a")
        XCTAssertEqual(SpanishTranslatorAPI.maxTranscribeAudioBytes, 4 * 1024 * 1024)
    }

    func testNormalizeTranscribeText() {
        XCTAssertEqual(SpanishTranslatorAPI.normalizeTranscribeText(["text": "  Où  est\nle breaker? "]), "Où est le breaker?")
        XCTAssertEqual(SpanishTranslatorAPI.normalizeTranscribeText("{\"text\":\"hola\"}"), "hola")
        XCTAssertEqual(SpanishTranslatorAPI.normalizeTranscribeText("plain words"), "plain words")
        XCTAssertNil(SpanishTranslatorAPI.normalizeTranscribeText(["text": "   "]))
        XCTAssertNil(SpanishTranslatorAPI.normalizeTranscribeText(["nope": 1]))
        XCTAssertNil(SpanishTranslatorAPI.normalizeTranscribeText(nil))
        let long = String(repeating: "a ", count: 3000)
        XCTAssertLessThanOrEqual(SpanishTranslatorAPI.normalizeTranscribeText(long)?.count ?? 0, SpanishTranslatorAPI.maxSourceCharacters)
    }

    func testFormatTranscribeError() {
        let endpoint = "https://api.beckify.com/api/translate/transcribe"
        XCTAssertTrue(SpanishTranslatorAPI.formatTranscribeError(status: 0, message: nil, endpoint: endpoint).contains("network"))
        XCTAssertEqual(SpanishTranslatorAPI.formatTranscribeError(status: 422, message: "No speech was heard in the recording.", endpoint: endpoint), "No speech was heard in the recording.")
        XCTAssertTrue(SpanishTranslatorAPI.formatTranscribeError(status: 413, message: nil, endpoint: endpoint).contains("too long"))
        XCTAssertTrue(SpanishTranslatorAPI.formatTranscribeError(status: 429, message: nil, endpoint: endpoint).contains("Too many"))
        XCTAssertTrue(SpanishTranslatorAPI.formatTranscribeError(status: 404, message: nil, endpoint: endpoint).contains("404"))
        XCTAssertEqual(SpanishTranslatorAPI.formatTranscribeError(status: 502, message: "Provider said no.", endpoint: endpoint), "Provider said no.")
        XCTAssertTrue(SpanishTranslatorAPI.formatTranscribeError(status: 500, message: nil, endpoint: endpoint).contains("500"))
    }

    // MARK: Chips, copy, layout

    func testAutoQuickPhrasesAreBalancedAcrossThreeLanguages() {
        let phrases = SpanishTranslatorAPI.quickPhrases(direction: .auto)
        XCTAssertEqual(phrases.count, 12)
        XCTAssertEqual(Set(phrases).count, 12)
        for index in stride(from: 0, to: 12, by: 3) {
            XCTAssertTrue(SpanishTranslatorAPI.quickTranslatePhrases.contains(phrases[index]))
            XCTAssertTrue(SpanishTranslatorAPI.quickSpanishTranslatePhrases.contains(phrases[index + 1]))
            XCTAssertTrue(SpanishTranslatorAPI.quickFrenchTranslatePhrases.contains(phrases[index + 2]))
        }
        XCTAssertEqual(SpanishTranslatorAPI.quickPhrases(direction: .englishToSpanish).count, 12)
        XCTAssertFalse(SpanishTranslatorAPI.nextRandomTestPhrase(direction: .auto).isEmpty)
    }

    func testAutoCopyAndSpeechLocales() {
        XCTAssertTrue(SpanishTranslatorAPI.emptySourceMessage(direction: .auto).contains("English, Spanish, or French"))
        XCTAssertFalse(SpanishTranslatorAPI.speechUnavailableMessage(direction: .auto).isEmpty)
        XCTAssertFalse(SpanishTranslatorAPI.modeHelp(direction: .auto, voiceMode: .clean).isEmpty)
        XCTAssertTrue(SpanishTranslatorAPI.statusHelp(direction: .auto).contains("Canadian French"))
        XCTAssertFalse(SpanishTranslatorAPI.playbackHelp(direction: .auto).isEmpty)
        XCTAssertFalse(SpanishTranslatorAPI.quickLinesHelp(direction: .auto).isEmpty)
        XCTAssertFalse(SpanishTranslatorAPI.typedPlaceholder(direction: .auto).isEmpty)
        let locales = SpanishTranslatorAPI.speechLocaleCandidates(direction: .auto)
        XCTAssertEqual(Set(locales).count, locales.count)
        XCTAssertTrue(locales.contains(where: { $0.hasPrefix("en") }))
        XCTAssertTrue(locales.contains(where: { $0.hasPrefix("es") }))
        XCTAssertTrue(locales.contains(where: { $0.hasPrefix("fr") }))
        XCTAssertEqual(SpanishTranslatorAPI.bestSpeechLocale(direction: .auto, available: ["fr-CA", "en-US"]), "en-US")
        let disclaimer = SpanishTranslatorAPI.disclaimer(direction: .auto)
        XCTAssertTrue(disclaimer.contains("api.beckify.com"))
        XCTAssertTrue(disclaimer.contains("discarded without saving"))
        XCTAssertEqual(SpanishTranslatorAPI.disclaimer(direction: .englishToSpanish), SpanishTranslatorAPI.disclaimer)
    }

    func testLayoutIdentifiersAndAttentionButton() {
        XCTAssertEqual(CrewTalkAccessibilityID.detectedDirection, "spanishTranslator.detectedDirection")
        XCTAssertEqual(CrewTalkAccessibilityID.partnerLanguage, "spanishTranslator.partnerLanguage")
        XCTAssertEqual(CrewTalkAccessibilityID.direction, "spanishTranslator.direction")
        XCTAssertTrue(CrewTalkScreenLayout.showsAttentionButton(direction: .auto))
        XCTAssertTrue(CrewTalkScreenLayout.showsAttentionButton(direction: .englishToSpanish))
        XCTAssertTrue(CrewTalkScreenLayout.showsAttentionButton(direction: .englishToFrench))
        XCTAssertFalse(CrewTalkScreenLayout.showsAttentionButton(direction: .spanishToEnglish))
        XCTAssertFalse(CrewTalkScreenLayout.showsAttentionButton(direction: .frenchToEnglish))
    }

    // MARK: Offline language detection mapping

    /// The app maps `NLLanguageRecognizer` output (`es`, `fr`, else English) through the same helper.
    func testOfflineDetectionDirectionMapping() {
        let cases: [(String?, CrewTalkPartnerLanguage, SpanishTranslateDirection)] = [
            ("es", .spanish, .spanishToEnglish),
            ("es", .french, .spanishToEnglish),
            ("fr", .spanish, .frenchToEnglish),
            ("fr", .french, .frenchToEnglish),
            ("en", .spanish, .englishToSpanish),
            ("en", .french, .englishToFrench),
            ("und", .french, .englishToFrench),
            (nil, .spanish, .englishToSpanish),
        ]
        for (detected, partner, expected) in cases {
            let way = SpanishTranslateDirection.auto.resolvedDirection(detectedSource: detected, partnerLanguage: partner)
            XCTAssertEqual(way, expected, "\(detected ?? "nil") + \(partner)")
            let candidates = SpanishTranslatorAPI.appleTranslationCandidates(direction: way)
            XCTAssertFalse(candidates.sources.isEmpty)
            XCTAssertFalse(candidates.targets.isEmpty)
        }
        // The Apple draft carries the badge offline.
        var draft = SpanishTranslatorAPI.appleOnDeviceDraft(translation: "Where's the breaker?", sourceText: "Où est le breaker?", targetLanguageID: "en", sourceLanguageID: "fr")
        draft.autoDetected = true
        draft.detectedSource = "fr"
        draft.resolvedDirection = .frenchToEnglish
        XCTAssertEqual(draft.engine, "apple")
        XCTAssertEqual(draft.detectedDirectionBadge, "Detected: FR → EN")
    }

    func testAutoRecordingConstants() {
        XCTAssertEqual(SpanishTranslatorAPI.statusListeningAuto, "Listening · Auto-detect")
        XCTAssertEqual(SpanishTranslatorAPI.statusTranscribing, "Transcribing")
        // 60 s of 16 kHz mono AAC at ~32 kbit/s is ~240 KB, far below the 4 MB server cap.
        XCTAssertLessThan(SpanishTranslatorAPI.autoRecordMaxSeconds * 32_000 / 8, SpanishTranslatorAPI.maxTranscribeAudioBytes)
        XCTAssertGreaterThan(SpanishTranslatorAPI.autoRecordMinBytes, 0)
    }

    func testStateMachineAcceptsAutoDirection() {
        var state = CrewTalkState(direction: .auto)
        XCTAssertEqual(state.direction, .auto)
        XCTAssertTrue(CrewTalkMember.roster(for: .auto).contains(state.crew))
        _ = state
        state = CrewTalkState()
        XCTAssertEqual(state.direction, .englishToSpanish)
    }
}
