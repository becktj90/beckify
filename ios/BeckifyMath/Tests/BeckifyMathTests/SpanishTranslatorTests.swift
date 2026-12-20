import XCTest
@testable import BeckifyMath

final class SpanishTranslatorTests: XCTestCase {
    override func setUp() {
        super.setUp()
        // These tests pin exact Tito templates; TitoVoiceVarietyTests covers the variety layer.
        TitoVoiceVariety.isEnabled = false
    }

    override func tearDown() {
        TitoVoiceVariety.isEnabled = true
        super.tearDown()
    }

    func testTranslateURLDefaultsToApiBeckify() {
        let url = SpanishTranslatorAPI.defaultTranslateURL()
        XCTAssertEqual(url?.absoluteString, "https://api.beckify.com/api/translate")
    }

    func testCustomHTTPSEndpointWins() {
        let url = SpanishTranslatorAPI.translateURL(
            customEndpoint: "https://example.com/custom-translate"
        )
        XCTAssertEqual(url?.absoluteString, "https://example.com/custom-translate")
    }

    func testHTTPCustomEndpointFallsBackToDefault() {
        // Same rule as BeckifyVisionAPI: non-HTTPS custom is ignored; default API wins.
        let url = SpanishTranslatorAPI.translateURL(customEndpoint: "http://insecure.example/translate")
        XCTAssertEqual(url?.absoluteString, "https://api.beckify.com/api/translate")
    }

    func testAuthorizationTokenOnlyForCustomHTTPSEndpoint() {
        XCTAssertEqual(SpanishTranslatorAPI.authorizationToken(customEndpoint: nil, token: "secret-token"), "")
        XCTAssertEqual(
            SpanishTranslatorAPI.authorizationToken(customEndpoint: "http://insecure.example/translate", token: "secret-token"),
            ""
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.authorizationToken(customEndpoint: "https://proxy.example/translate", token: " secret-token "),
            "secret-token"
        )
    }

    func testClampSourceText() {
        let short = SpanishTranslatorAPI.clampSourceText("  hola  ")
        XCTAssertEqual(short, "hola")
        let long = String(repeating: "a", count: SpanishTranslatorAPI.maxSourceCharacters + 50)
        let clamped = SpanishTranslatorAPI.clampSourceText(long)
        XCTAssertEqual(clamped.count, SpanishTranslatorAPI.maxSourceCharacters)
    }

    func testNormalizeDraft() {
        let raw: [String: Any] = [
            "task": "translate",
            "translation": "¿Dónde está el breaker?",
            "dialect": "cuban_florida_latam",
            "sourceText": "Where is the breaker?",
            "provider": "openai",
            "model": "gpt-4o-mini",
        ]
        let draft = SpanishTranslatorAPI.normalizeDraft(raw)
        XCTAssertEqual(draft?.translation, "¿Dónde está el breaker?")
        XCTAssertEqual(draft?.sourceText, "Where is the breaker?")
        XCTAssertEqual(draft?.engine, "beckify")
        XCTAssertTrue(draft?.displayDialect.lowercased().contains("spanish") == true)
        XCTAssertFalse(draft?.displayDialect.lowercased().contains("cuban") == true)
        XCTAssertFalse(draft?.displayDialect.lowercased().contains("florida") == true)
    }

    func testNormalizeDraftRejectsEmptyTranslation() {
        XCTAssertNil(SpanishTranslatorAPI.normalizeDraft(["translation": "  "]))
    }

    func testRequestBodyShape() throws {
        let body = SpanishTranslatorAPI.requestBody(text: "Hello")
        XCTAssertEqual(body["task"] as? String, "translate")
        XCTAssertEqual(body["text"] as? String, "Hello")
        XCTAssertEqual(body["targetLanguage"] as? String, "es")
        let data = try SpanishTranslatorAPI.requestJSON(text: "Hello")
        XCTAssertFalse(data.isEmpty)
    }

    func testSpanishVoiceRankingPrefersUSThenMX() {
        XCTAssertGreaterThan(
            SpanishTranslatorAPI.spanishVoiceScore(language: "es-US"),
            SpanishTranslatorAPI.spanishVoiceScore(language: "es-MX")
        )
        XCTAssertGreaterThan(
            SpanishTranslatorAPI.spanishVoiceScore(language: "es-MX"),
            SpanishTranslatorAPI.spanishVoiceScore(language: "es-ES")
        )
        XCTAssertEqual(SpanishTranslatorAPI.spanishVoiceScore(language: "en-US"), -1)

        let best = SpanishTranslatorAPI.bestSpanishVoiceLanguage(
            from: ["en-US", "es-ES", "es-MX", "es-US", "fr-FR"]
        )
        XCTAssertEqual(best, "es-US")

        let mexicoOnly = SpanishTranslatorAPI.bestSpanishVoiceLanguage(from: ["es-ES", "es-MX"])
        XCTAssertEqual(mexicoOnly, "es-MX")
    }

    func testVoiceFallbackNote() {
        let us = SpanishTranslatorAPI.voiceFallbackNote(
            selectedLanguage: "es-US",
            genderLabel: "male",
            voiceName: "Juan"
        )
        XCTAssertTrue(us.lowercased().contains("es-us") || us.lowercased().contains("juan"))
        XCTAssertTrue(us.lowercased().contains("male"))
        let empty = SpanishTranslatorAPI.voiceFallbackNote(selectedLanguage: nil)
        XCTAssertTrue(empty.lowercased().contains("no spanish"))
        XCTAssertTrue(empty.lowercased().contains("openai") || empty.lowercased().contains("neural"))
    }

    func testJobsiteVoiceScorePrefersMaleUS() {
        let maleUS = SpanishTranslatorAPI.jobsiteVoiceScore(language: "es-US", genderRaw: 1, qualityRaw: 2)
        let femaleUS = SpanishTranslatorAPI.jobsiteVoiceScore(language: "es-US", genderRaw: 2, qualityRaw: 2)
        let maleMX = SpanishTranslatorAPI.jobsiteVoiceScore(language: "es-MX", genderRaw: 1, qualityRaw: 1)
        XCTAssertGreaterThan(maleUS, femaleUS)
        XCTAssertGreaterThan(maleUS, maleMX)
        XCTAssertEqual(SpanishTranslatorAPI.jobsiteSpeechRateFactor, Float(0.84), accuracy: 0.001)
        XCTAssertEqual(SpanishTranslatorAPI.jobsitePitchMultiplier, Float(0.86), accuracy: 0.001)
    }

    func testCatalogPolicyAndHowItWorks() {
        XCTAssertTrue(ToolCalculationPolicy.knownToolIDs.contains("spanishTranslator"))
        XCTAssertEqual(ToolCalculationPolicy.mode(forToolID: "spanishTranslator"), .explicit)
        XCTAssertEqual(ToolHomeAreaPolicy.area(forToolID: "spanishTranslator"), .field)
        XCTAssertEqual(ToolHomeAreaPolicy.shelf(forToolID: "spanishTranslator"), .crew)
        let copy = ToolHowItWorksCatalog.copy(forToolID: "spanishTranslator")
        XCTAssertNotNil(copy)
        let joined = (copy!.summary + " " + copy!.bullets.joined(separator: " ")).lowercased()
        XCTAssertTrue(joined.contains("spanish"))
        // Clean/Jobsite chrome is off the Crew Talk screen; HowItWorks covers dock + Speak instead.
        XCTAssertFalse(joined.contains("clean") || joined.contains("jobsite"))
        XCTAssertTrue(joined.contains("dock") && joined.contains("speak"))
        XCTAssertTrue(joined.contains("bodie") && joined.contains("tito") && joined.contains("junie") && joined.contains("pearl") && joined.contains("sloane"))
        XCTAssertTrue(joined.contains("cuban"))
        XCTAssertFalse(joined.contains("florida"))
        XCTAssertFalse(joined.contains("smart-ass"))
        XCTAssertFalse(joined.contains("profane"))
        XCTAssertFalse(joined.contains("comedy"))
        XCTAssertTrue(joined.contains("on-device") || joined.contains("apple translation") || joined.contains("apple voice"))
        XCTAssertTrue(joined.contains("chip") || joined.contains("quick") || joined.contains("test"))
        XCTAssertTrue(joined.contains("hey") || joined.contains("attention"))
        XCTAssertTrue(joined.contains("/api/speak") || joined.contains("neural") || joined.contains("openai"))
    }

    func testQuickTranslatePhrasesAndRandom() {
        let phrases = SpanishTranslatorAPI.quickTranslatePhrases
        XCTAssertGreaterThanOrEqual(phrases.count, 8)
        XCTAssertLessThanOrEqual(phrases.count, 12)
        XCTAssertEqual(Set(phrases).count, phrases.count, "quick phrases must be unique")
        for phrase in phrases {
            XCTAssertFalse(phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertLessThanOrEqual(phrase.count, 80)
        }
        XCTAssertTrue(phrases.contains(where: { $0.lowercased().contains("breaker") }))
        XCTAssertTrue(phrases.contains(where: { $0.lowercased().contains("power") }))
        let a = SpanishTranslatorAPI.nextRandomTestPhrase(excluding: nil)
        XCTAssertTrue(phrases.contains(a))
        let b = SpanishTranslatorAPI.nextRandomTestPhrase(excluding: a)
        XCTAssertTrue(phrases.contains(b))
        if phrases.count > 1 {
            // Best-effort: avoid immediate repeat when pool allows.
            XCTAssertNotEqual(a, b)
        }
    }

    func testAttentionCallPhrasesAndLabels() {
        let phrases = SpanishTranslatorAPI.attentionCallPhrases
        XCTAssertGreaterThanOrEqual(phrases.count, 4)
        XCTAssertLessThanOrEqual(phrases.count, 8)
        XCTAssertEqual(Set(phrases).count, phrases.count, "attention phrases must be unique")
        for phrase in phrases {
            XCTAssertFalse(phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertLessThanOrEqual(phrase.count, 40)
        }
        XCTAssertTrue(phrases.contains(where: { $0.lowercased().contains("hey") }))
        XCTAssertTrue(phrases.contains(where: { $0.lowercased().contains("look") || $0.lowercased().contains("hold") || $0.lowercased().contains("wait") }))
        let a = SpanishTranslatorAPI.nextAttentionCallPhrase(excluding: nil)
        XCTAssertTrue(phrases.contains(a))
        let b = SpanishTranslatorAPI.nextAttentionCallPhrase(excluding: a)
        XCTAssertTrue(phrases.contains(b))
        if phrases.count > 1 {
            XCTAssertNotEqual(a, b)
        }
        XCTAssertEqual(SpanishTranslatorAPI.attentionButtonTitle, "Hey!")
        XCTAssertEqual(SpanishTranslatorAPI.attentionButtonAccessibilityLabel, "Get attention")
        let help = SpanishTranslatorAPI.attentionButtonHelp.lowercased()
        XCTAssertTrue(help.contains("attention") || help.contains("translate"))
        XCTAssertFalse(help.contains("cuban"))
        XCTAssertFalse(help.contains("florida"))
        XCTAssertFalse(SpanishTranslatorAPI.attentionButtonTitle.lowercased().contains("cuban"))
        XCTAssertFalse(SpanishTranslatorAPI.attentionButtonAccessibilityLabel.lowercased().contains("oy"))
    }

    func testVoiceModeLabelsAndRequestBodies() throws {
        XCTAssertEqual(SpanishVoiceMode.jobsite.uiLabel, "Jobsite")
        XCTAssertEqual(SpanishVoiceMode.clean.uiLabel, "Clean")
        XCTAssertEqual(SpanishVoiceMode.jobsite.defaultSpeakVoice, "onyx")
        XCTAssertEqual(SpanishVoiceMode.clean.defaultSpeakVoice, "nova")
        XCTAssertEqual(SpanishVoiceMode.clean.defaultSpeakVoice(language: "en"), "echo")
        XCTAssertEqual(SpanishVoiceMode.jobsite.defaultSpeakVoice(language: "en"), "echo")
        XCTAssertEqual(SpanishVoiceMode.clean.defaultSpeakVoice(language: "es"), "nova")
        XCTAssertFalse(SpanishVoiceMode.jobsite.uiLabel.lowercased().contains("cuban"))
        XCTAssertFalse(SpanishVoiceMode.clean.uiLabel.lowercased().contains("princess"))
        let jobsite = SpanishTranslatorAPI.requestBody(text: "Hello", voiceMode: .jobsite)
        XCTAssertEqual(jobsite["voiceMode"] as? String, "jobsite")
        let clean = try SpanishTranslatorAPI.speakRequestJSON(text: "Hola", voiceMode: .clean)
        XCTAssertFalse(clean.isEmpty)
        let note = SpanishTranslatorAPI.neuralVoiceNote(voiceMode: .clean)
        XCTAssertTrue(note.lowercased().contains("clean"))
        XCTAssertFalse(note.lowercased().contains("cuban"))
        XCTAssertFalse(note.lowercased().contains("florida"))
        let draft = SpanishTranslationDraft(translation: "Hola", dialect: "cuban_florida_jobsite")
        XCTAssertEqual(draft.displayDialect, "Spanish · Jobsite")
        let cleanDraft = SpanishTranslationDraft(translation: "Hola", dialect: "cuban_florida_clean")
        XCTAssertEqual(cleanDraft.displayDialect, "Spanish · Clean")
    }

    func testStatusLabelsAndAppleDraft() {
        XCTAssertEqual(SpanishTranslatorAPI.statusViaBeckifyAI, "Translated via Beckify AI")
        XCTAssertEqual(SpanishTranslatorAPI.statusOnDevice, "Translated on device")
        let draft = SpanishTranslatorAPI.appleOnDeviceDraft(
            translation: "  Hola  ",
            sourceText: "Hello",
            targetLanguageID: "es-MX"
        )
        XCTAssertEqual(draft.translation, "Hola")
        XCTAssertEqual(draft.engine, "apple")
        XCTAssertEqual(draft.provider, "apple")
        XCTAssertEqual(draft.targetLanguage, "es-MX")
        XCTAssertTrue(draft.displayDialect.lowercased().contains("on-device")
            || draft.displayDialect.lowercased().contains("apple"))
    }

    func testShouldAttemptOnDeviceFallback() {
        XCTAssertTrue(SpanishTranslatorAPI.shouldAttemptOnDeviceFallback(httpStatus: 0))
        XCTAssertTrue(SpanishTranslatorAPI.shouldAttemptOnDeviceFallback(httpStatus: 404))
        XCTAssertTrue(SpanishTranslatorAPI.shouldAttemptOnDeviceFallback(httpStatus: 405))
        XCTAssertTrue(SpanishTranslatorAPI.shouldAttemptOnDeviceFallback(httpStatus: 503))
        XCTAssertTrue(SpanishTranslatorAPI.shouldAttemptOnDeviceFallback(httpStatus: 500))
        XCTAssertTrue(SpanishTranslatorAPI.shouldAttemptOnDeviceFallback(httpStatus: 429))
        // Successful 2xx should not request fallback from this helper.
        XCTAssertFalse(SpanishTranslatorAPI.shouldAttemptOnDeviceFallback(httpStatus: 200))
    }

    func testBothPathsFailedMessage() {
        let both = SpanishTranslatorAPI.bothPathsFailedMessage(
            apiError: "Cannot POST",
            onDeviceError: "languages missing"
        )
        XCTAssertTrue(both.contains("Cannot POST"))
        XCTAssertTrue(both.lowercased().contains("on-device") || both.contains("languages"))
        let need = SpanishTranslatorAPI.onDeviceUnavailableMessage(apiError: "HTTP 404")
        XCTAssertTrue(need.contains("HTTP 404"))
        XCTAssertTrue(need.contains("iOS 18"))
    }


    func testSpeakURLDefaultsToApiBeckify() {
        let url = SpanishTranslatorAPI.defaultSpeakURL()
        XCTAssertEqual(url?.absoluteString, "https://api.beckify.com/api/speak")
    }

    func testSpeakURLMapsTranslateCustomEndpoint() {
        let url = SpanishTranslatorAPI.speakURL(
            customEndpoint: "https://example.com/api/translate"
        )
        XCTAssertEqual(url?.absoluteString, "https://example.com/api/speak")
    }

    func testSpeakURLFallsBackWhenCustomIsNotTranslate() {
        let url = SpanishTranslatorAPI.speakURL(
            customEndpoint: "https://example.com/custom-translate"
        )
        XCTAssertEqual(url?.absoluteString, "https://api.beckify.com/api/speak")
    }

    func testClampSpeakTextAndRequestBody() throws {
        let short = SpanishTranslatorAPI.clampSpeakText("  ¡Oye!  ")
        XCTAssertEqual(short, "¡Oye!")
        let long = String(repeating: "a", count: SpanishTranslatorAPI.maxSpeakCharacters + 40)
        XCTAssertEqual(SpanishTranslatorAPI.clampSpeakText(long).count, SpanishTranslatorAPI.maxSpeakCharacters)
        let body = SpanishTranslatorAPI.speakRequestBody(text: "Hola")
        XCTAssertEqual(body["task"] as? String, "speak")
        XCTAssertEqual(body["voice"] as? String, "onyx")
        XCTAssertEqual(body["format"] as? String, "mp3")
        let data = try SpanishTranslatorAPI.speakRequestJSON(text: "Hola")
        XCTAssertFalse(data.isEmpty)
        let note = SpanishTranslatorAPI.neuralVoiceNote(model: "gpt-4o-mini-tts", voice: "onyx")
        XCTAssertTrue(note.lowercased().contains("onyx"))
        XCTAssertTrue(note.lowercased().contains("neural"))
    }

    func testReverseDirectionRequestAndSpeakBodies() throws {
        XCTAssertEqual(SpanishTranslateDirection.parse(nil), .englishToSpanish)
        XCTAssertEqual(SpanishTranslateDirection.parse("spanishToEnglish"), .spanishToEnglish)
        XCTAssertEqual(SpanishTranslateDirection.parse("es-en"), .spanishToEnglish)
        XCTAssertEqual(SpanishTranslateDirection.englishToSpanish.sourceLanguage, "en")
        XCTAssertEqual(SpanishTranslateDirection.englishToSpanish.targetLanguage, "es")
        XCTAssertEqual(SpanishTranslateDirection.spanishToEnglish.sourceLanguage, "es")
        XCTAssertEqual(SpanishTranslateDirection.spanishToEnglish.targetLanguage, "en")
        XCTAssertEqual(SpanishTranslateDirection.spanishToEnglish.speakLanguage, "en")
        XCTAssertEqual(SpanishTranslateDirection.storageKey, "spanishTranslator.direction")

        let body = SpanishTranslatorAPI.requestBody(
            text: "¿Dónde está el breaker?",
            sourceLanguage: SpanishTranslateDirection.spanishToEnglish.sourceLanguage,
            targetLanguage: SpanishTranslateDirection.spanishToEnglish.targetLanguage,
            voiceMode: .jobsite
        )
        XCTAssertEqual(body["sourceLanguage"] as? String, "es")
        XCTAssertEqual(body["targetLanguage"] as? String, "en")
        XCTAssertEqual(body["voiceMode"] as? String, "jobsite")
        XCTAssertEqual(body["mode"] as? String, "jobsite")
        let data = try SpanishTranslatorAPI.requestJSON(
            text: "Corta la corriente.",
            sourceLanguage: "es",
            targetLanguage: "en",
            voiceMode: .clean
        )
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["targetLanguage"] as? String, "en")
        XCTAssertEqual(object["voiceMode"] as? String, "clean")

        let speak = SpanishTranslatorAPI.speakRequestBody(
            text: "Kill the power.",
            voiceMode: .jobsite,
            language: SpanishTranslateDirection.spanishToEnglish.speakLanguage
        )
        XCTAssertEqual(speak["language"] as? String, "en")
        XCTAssertEqual(speak["task"] as? String, "speak")
        XCTAssertEqual(speak["voice"] as? String, "echo")
        let speakCleanEN = SpanishTranslatorAPI.speakRequestBody(
            text: "Kill the power.",
            voiceMode: .clean,
            language: "en"
        )
        XCTAssertEqual(speakCleanEN["voice"] as? String, "echo", "ES→EN stays the California voice even in Clean")
        let defaultSpeak = SpanishTranslatorAPI.speakRequestBody(text: "Hola")
        XCTAssertEqual(defaultSpeak["language"] as? String, "es")
        XCTAssertEqual(defaultSpeak["voice"] as? String, "onyx")
        let cleanES = SpanishTranslatorAPI.speakRequestBody(text: "Hola", voiceMode: .clean, language: "es")
        XCTAssertEqual(cleanES["voice"] as? String, "nova")
        let deepSouth = SpanishTranslatorAPI.speakRequestBody(
            text: "Hand me that conduit.",
            voiceMode: .jobsite,
            language: "es",
            delivery: SpanishTranslatorAPI.deepSouthDelivery
        )
        XCTAssertEqual(deepSouth["voice"] as? String, "ballad")
        XCTAssertEqual(deepSouth["language"] as? String, "en")
        XCTAssertEqual(deepSouth["voiceMode"] as? String, "deepSouth")
        XCTAssertEqual(deepSouth["text"] as? String, "Hand me that conduit.")
        XCTAssertFalse((deepSouth["text"] as? String ?? "").lowercased().contains("y'all"))
    }

    func testSpanishQuickPhrasesAndSpeechLocales() {
        let phrases = SpanishTranslatorAPI.quickSpanishTranslatePhrases
        XCTAssertEqual(phrases.count, SpanishTranslatorAPI.quickTranslatePhrases.count)
        XCTAssertGreaterThanOrEqual(phrases.count, 8)
        XCTAssertLessThanOrEqual(phrases.count, 12)
        XCTAssertEqual(Set(phrases).count, phrases.count)
        let joined = phrases.joined(separator: " ").lowercased()
        XCTAssertTrue(joined.contains("breaker"))
        XCTAssertTrue(joined.contains("corriente") || joined.contains("vivo"))
        XCTAssertTrue(joined.contains("conduit"))
        XCTAssertTrue(joined.contains("alambre") || joined.contains("wire"))
        XCTAssertTrue(joined.contains("escalera"))
        XCTAssertTrue(joined.contains("cabeza"))
        XCTAssertFalse(joined.contains("vosotros"))
        XCTAssertEqual(
            SpanishTranslatorAPI.quickPhrases(direction: .englishToSpanish),
            SpanishTranslatorAPI.quickTranslatePhrases
        )
        let pick = SpanishTranslatorAPI.nextRandomTestPhrase(direction: .spanishToEnglish, excluding: nil)
        XCTAssertTrue(phrases.contains(pick))

        XCTAssertEqual(
            SpanishTranslatorAPI.bestSpeechLocale(
                direction: .spanishToEnglish,
                available: ["en-US", "es-ES", "es-MX", "es_US"]
            ),
            "es_US"
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.bestSpeechLocale(
                direction: .spanishToEnglish,
                available: ["en-US", "es-ES", "es-MX"]
            ),
            "es-MX"
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.bestSpeechLocale(
                direction: .spanishToEnglish,
                available: ["en-US", "fr-FR"]
            ),
            nil
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.bestSpeechLocale(
                direction: .englishToSpanish,
                available: ["es-US", "en-GB", "en-US"]
            ),
            "en-US"
        )
        let unavailable = SpanishTranslatorAPI.speechUnavailableMessage(direction: .spanishToEnglish).lowercased()
        XCTAssertTrue(unavailable.contains("spanish"))
        XCTAssertTrue(unavailable.contains("type"))
        XCTAssertEqual(
            SpanishTranslatorAPI.emptySourceMessage(direction: .englishToSpanish),
            "Say or type something in English first."
        )
    }

    func testAppleDraftReverseDirection() {
        let draft = SpanishTranslatorAPI.appleOnDeviceDraft(
            translation: "  Kill the power.  ",
            sourceText: "Corta la corriente.",
            targetLanguageID: "en-US",
            sourceLanguageID: "es-US"
        )
        XCTAssertEqual(draft.translation, "Kill the power.")
        XCTAssertEqual(draft.engine, "apple")
        XCTAssertEqual(draft.sourceLanguage, "es-US")
        XCTAssertEqual(draft.targetLanguage, "en-US")
        XCTAssertEqual(draft.resultLanguageLabel, "English")
        XCTAssertTrue(draft.displayDialect.lowercased().contains("english"))
        XCTAssertTrue(draft.displayDialect.lowercased().contains("on-device")
            || draft.displayDialect.lowercased().contains("apple"))
        XCTAssertFalse(draft.displayDialect.lowercased().contains("cuban"))
        XCTAssertFalse(draft.displayDialect.lowercased().contains("florida"))

        let cloud = SpanishTranslationDraft(
            translation: "Where's the breaker?",
            dialect: "english_jobsite",
            sourceText: "¿Dónde está el breaker?",
            sourceLanguage: "es",
            targetLanguage: "en",
            engine: "beckify"
        )
        XCTAssertEqual(cloud.displayDialect, "English · Jobsite")
        let clean = SpanishTranslationDraft(
            translation: "Where is the breaker?",
            dialect: "english_clean",
            sourceLanguage: "es",
            targetLanguage: "en"
        )
        XCTAssertEqual(clean.displayDialect, "English · Clean")
        let pair = SpanishTranslatorAPI.appleTranslationCandidates(direction: .spanishToEnglish)
        XCTAssertEqual(pair.targets.first, "en-US")
        XCTAssertTrue(pair.sources.first?.hasPrefix("es") == true)
        let forward = SpanishTranslatorAPI.appleTranslationCandidates(direction: .englishToSpanish)
        XCTAssertEqual(forward.sources, ["en"])
        XCTAssertEqual(forward.targets.first, "es-MX")
    }

    func testReverseHelpCopyHasNoDialectBranding() {
        let help = (
            SpanishTranslatorAPI.reverseAttentionHelp + " "
            + SpanishTranslatorAPI.modeHelp(direction: .spanishToEnglish, voiceMode: .jobsite) + " "
            + SpanishTranslatorAPI.statusHelp(direction: .spanishToEnglish) + " "
            + SpanishTranslatorAPI.playbackHelp(direction: .spanishToEnglish)
        ).lowercased()
        XCTAssertTrue(help.contains("english"))
        XCTAssertTrue(help.contains("spanish"))
        XCTAssertFalse(help.contains("cuban"))
        XCTAssertFalse(help.contains("florida"))
        XCTAssertTrue(SpanishTranslatorAPI.reverseAttentionHelp.lowercased().contains("hey"))
        let forward = SpanishTranslatorAPI.statusHelp(direction: .englishToSpanish).lowercased()
        XCTAssertTrue(forward.contains("hey"))
        XCTAssertTrue(forward.contains("apple"))
        let how = ToolHowItWorksCatalog.copy(forToolID: "spanishTranslator")
        let joined = ((how?.summary ?? "") + " " + (how?.bullets.joined(separator: " ") ?? "")).lowercased()
        XCTAssertTrue(joined.contains("spanish → english") || joined.contains("spanish speech"))
        XCTAssertTrue(joined.contains("english → spanish") || joined.contains("english speech"))
        XCTAssertTrue(joined.contains("bodie") && joined.contains("tito") && joined.contains("junie"))
        XCTAssertTrue(joined.contains("eleven_v3") || joined.contains("/api/speak"))
        XCTAssertFalse(joined.contains("comedy"))
        XCTAssertFalse(joined.contains("stoner"))
    }

    func testEnglishVoiceRankingPrefersUS() {
        XCTAssertGreaterThan(
            SpanishTranslatorAPI.englishVoiceScore(language: "en-US"),
            SpanishTranslatorAPI.englishVoiceScore(language: "en-GB")
        )
        XCTAssertEqual(SpanishTranslatorAPI.englishVoiceScore(language: "es-US"), -1)
        XCTAssertEqual(
            SpanishTranslatorAPI.bestEnglishVoiceLanguage(from: ["es-MX", "en-GB", "en-US"]),
            "en-US"
        )
        let maleUS = SpanishTranslatorAPI.englishPlaybackVoiceScore(language: "en-US", genderRaw: 1, qualityRaw: 1)
        let femaleUS = SpanishTranslatorAPI.englishPlaybackVoiceScore(language: "en-US", genderRaw: 2, qualityRaw: 2)
        XCTAssertGreaterThan(maleUS, femaleUS)
        let note = SpanishTranslatorAPI.englishVoiceFallbackNote(selectedLanguage: "en-US", genderLabel: "male", voiceName: "Aaron")
        XCTAssertTrue(note.lowercased().contains("en-us") || note.lowercased().contains("aaron"))
        XCTAssertTrue(note.lowercased().contains("device voices"))
        XCTAssertTrue(note.lowercased().contains("crew"))
        XCTAssertFalse(note.lowercased().contains("cuban"))
        XCTAssertFalse(note.lowercased().contains("comedy"))
        let neuralEN = SpanishTranslatorAPI.neuralVoiceNote(voiceMode: .clean, language: "en")
        XCTAssertTrue(neuralEN.lowercased().contains("california"))
        XCTAssertTrue(neuralEN.lowercased().contains("echo"))
        XCTAssertFalse(neuralEN.lowercased().contains("stoner"))
        let neuralES = SpanishTranslatorAPI.neuralVoiceNote(voiceMode: .jobsite, language: "es")
        XCTAssertFalse(neuralES.lowercased().contains("california"))
        XCTAssertTrue(neuralES.lowercased().contains("gravelly"))
        XCTAssertTrue(SpanishTranslatorAPI.neuralVoiceNote(voiceMode: .jobsite, language: "en").contains("California"))
        let deepNote = SpanishTranslatorAPI.neuralVoiceNote(voice: "", language: "en", delivery: "deepSouth")
        XCTAssertTrue(deepNote.contains("Deep South"))
        XCTAssertTrue(deepNote.contains("ballad"))
        XCTAssertFalse(deepNote.lowercased().contains("comedy"))
        XCTAssertLessThan(SpanishTranslatorAPI.speechPitchMultiplier(voiceMode: .jobsite), SpanishTranslatorAPI.speechPitchMultiplier(voiceMode: .clean))
        XCTAssertLessThan(SpanishTranslatorAPI.speechRateFactor(voiceMode: .jobsite), SpanishTranslatorAPI.speechRateFactor(voiceMode: .clean))
        XCTAssertEqual(SpanishTranslatorAPI.preparingAudioStatus, "Preparing voice…")
        XCTAssertEqual(SpanishTranslatorAPI.statusPreparingVoice, "Preparing voice…")
        XCTAssertEqual(SpanishTranslatorAPI.statusFinishingTranscript, "Finishing transcript")
        XCTAssertEqual(SpanishTranslatorAPI.statusPlaying, "Playing")
        XCTAssertEqual(SpanishTranslatorAPI.statusCancelled, "Cancelled")
        XCTAssertEqual(SpanishTranslatorAPI.preparingVoiceStatus(elapsedSeconds: 2), "Preparing voice…")
        XCTAssertEqual(SpanishTranslatorAPI.preparingVoiceStatus(elapsedSeconds: 3), "Still preparing your voice… 3s")
        XCTAssertEqual(SpanishTranslatorAPI.preparingVoiceStatus(elapsedSeconds: 12), "Still preparing your voice… 12s")
        XCTAssertEqual(SpanishTranslatorAPI.speakNowDeviceVoiceTitle, "Speak now with device voice")
        XCTAssertEqual(SpanishTranslatorAPI.cancelActionTitle, "Cancel")
    }

    func testDisclaimerMentionsSpeakAPI() {
        let d = SpanishTranslatorAPI.disclaimer.lowercased()
        XCTAssertTrue(d.contains("/api/speak") || d.contains("neural"))
        XCTAssertTrue(d.contains("fallback") || d.contains("avspeech") || d.contains("apple"))
        XCTAssertTrue(d.contains("clean") && d.contains("jobsite"))
        XCTAssertTrue(d.contains("hey") || d.contains("attention"))
        XCTAssertFalse(d.contains("cuban"))
        XCTAssertFalse(d.contains("florida"))
        XCTAssertFalse(d.contains("profane"))
        XCTAssertFalse(d.contains("smart-ass"))
        XCTAssertFalse(d.contains("comedy"))
        XCTAssertFalse(d.contains("stoner"))
        XCTAssertTrue(d.contains("bodie hale"))
        XCTAssertTrue(d.contains("tito solano"))
        XCTAssertTrue(d.contains("junie pell"))
        XCTAssertTrue(d.contains("pearl"))
        XCTAssertTrue(d.contains("sloane merritt"))
        XCTAssertTrue(d.contains("eleven_v3"))
    }


    func testCrewTalkMembersAndSpeakBody() throws {
        XCTAssertEqual(CrewTalkMember.allCases.count, 18)
        XCTAssertEqual(CrewTalkMember.parse(nil), .titoSolano)
        XCTAssertEqual(CrewTalkMember.parse("bodie"), .bodieHale)
        XCTAssertEqual(CrewTalkMember.parse("Junie Pell"), .juniePell)
        XCTAssertEqual(CrewTalkMember.bodieHale.voiceID, "XVO6RhOYU9ZEKHFXrx6b")
        XCTAssertEqual(CrewTalkMember.titoSolano.voiceID, "goyf4sY4AqSvMIeO1hb5")
        XCTAssertEqual(CrewTalkMember.lupitaReyes.voiceID, "iGXRQ0smdhSFlb6iV1Pr")
        XCTAssertTrue(CrewTalkMember.lupitaReyes.isReleased)
        XCTAssertEqual(CrewTalkMember.lupitaReyes.speakLanguage, "es")
        XCTAssertEqual(CrewTalkMember.lupitaReyes.portraitAssetName, "crewLupitaReyes")
        XCTAssertEqual(CrewTalkMember.lupitaReyes.talkAssetName, "crewLupitaReyesTalk")
        XCTAssertTrue(CrewTalkMember.lupitaReyes.prefersFemaleDeviceVoice)
        XCTAssertEqual(CrewTalkMember.parse("lupita"), .lupitaReyes)

        XCTAssertEqual(CrewTalkMember.juniePell.voiceID, "m2X69O7Xomk9219qo0Gy")
        XCTAssertEqual(CrewTalkMember.speakModel, "eleven_v3")
        XCTAssertEqual(CrewTalkMember.bodieHale.speakLanguage, "en")
        XCTAssertEqual(CrewTalkMember.titoSolano.speakLanguage, "es")
        XCTAssertEqual(CrewTalkMember.juniePell.speakLanguage, "en")
        XCTAssertEqual(CrewTalkMember.bodieHale.portraitAssetName, "crewBodieHale")
        XCTAssertEqual(CrewTalkMember.titoSolano.portraitAssetName, "crewTitoSolano")
        XCTAssertEqual(CrewTalkMember.juniePell.portraitAssetName, "crewJuniePell")
        XCTAssertEqual(CrewTalkMember.bodieHale.talkAssetName, "crewBodieHaleTalk")
        XCTAssertEqual(CrewTalkMember.titoSolano.talkAssetName, "crewTitoSolanoTalk")
        XCTAssertEqual(CrewTalkMember.juniePell.talkAssetName, "crewJuniePellTalk")
        XCTAssertEqual(CrewTalkMember.parse("Pearl"), .pearl)
        XCTAssertEqual(CrewTalkMember.parse("pearl"), .pearl)
        XCTAssertEqual(CrewTalkMember.pearl.displayName, "Pearl")
        XCTAssertEqual(CrewTalkMember.pearl.voiceID, "xDnrPZyqSbomyfOcnNpu")
        XCTAssertEqual(CrewTalkMember.pearl.speakLanguage, "en")
        XCTAssertEqual(CrewTalkMember.pearl.portraitAssetName, "crewPearl")
        XCTAssertEqual(CrewTalkMember.pearl.talkAssetName, "crewPearlTalk")
        XCTAssertTrue(CrewTalkMember.pearl.prefersFemaleDeviceVoice)
        XCTAssertTrue(CrewTalkMember.juniePell.prefersFemaleDeviceVoice)
        XCTAssertFalse(CrewTalkMember.bodieHale.prefersFemaleDeviceVoice)
        let names = CrewTalkMember.allCases.map(\.displayName).joined(separator: " ").lowercased()
        XCTAssertFalse(names.contains("comedy"))
        XCTAssertFalse(names.contains("stoner"))

        let tito = SpanishTranslatorAPI.speakRequestBody(text: "Pásame el conduit.", voiceMode: .jobsite, crew: .titoSolano)
        XCTAssertEqual(tito["voice"] as? String, CrewTalkMember.titoSolano.voiceID)
        XCTAssertEqual(tito["model"] as? String, "eleven_v3")
        XCTAssertEqual(tito["language"] as? String, "es")
        XCTAssertEqual(tito["voiceMode"] as? String, "jobsite")
        let bodie = SpanishTranslatorAPI.speakRequestBody(text: "Kill the power.", voiceMode: .clean, language: "es", crew: .bodieHale)
        XCTAssertEqual(bodie["voice"] as? String, "XVO6RhOYU9ZEKHFXrx6b")
        // Speak language follows the direction override (es), not Bodie's default en.
        XCTAssertEqual(bodie["language"] as? String, "es")
        XCTAssertEqual(bodie["model"] as? String, "eleven_v3")
        let junie = try SpanishTranslatorAPI.speakRequestJSON(text: "Leave that breaker be.", crew: .juniePell)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: junie) as? [String: Any])
        XCTAssertEqual(object["voice"] as? String, "m2X69O7Xomk9219qo0Gy")
        XCTAssertEqual(object["model"] as? String, "eleven_v3")
        XCTAssertEqual(object["stability"] as? Double ?? -1, CrewTalkMember.junieSpeakStability, accuracy: 0.001)
        XCTAssertEqual(object["similarity_boost"] as? Double ?? -1, CrewTalkMember.junieSpeakSimilarity, accuracy: 0.001)
        XCTAssertEqual(object["style"] as? Double ?? -1, CrewTalkMember.junieSpeakStyle, accuracy: 0.001)
        XCTAssertEqual(object["speed"] as? Double ?? -1, CrewTalkMember.junieSpeakSpeed, accuracy: 0.001)
        XCTAssertNil(bodie["stability"])
        let note = SpanishTranslatorAPI.neuralVoiceNote(model: "", crew: .bodieHale)
        XCTAssertTrue(note.contains("Bodie Hale"))
        XCTAssertTrue(note.contains("eleven_v3"))
        XCTAssertFalse(note.lowercased().contains("comedy"))
        let titoLine = SpanishTranslatorAPI.lineForCrew(crew: .titoSolano, english: "Kill the power.", spanish: "Corta la corriente.", fallback: "nope")
        XCTAssertNotEqual(titoLine, "Kill the power.")
        XCTAssertNotEqual(titoLine, "Corta la corriente.")
        XCTAssertTrue(titoLine.lowercased().contains("corriente"))
        assertTitoHitsProfanityCeiling(titoLine)
        let titoSamples = [
            "Hand me that conduit.",
            "Move the ladder.",
            "Watch your head.",
            "We need more wire.",
            "Who left this mess?",
            "Hola",
            "Stop talking and get that feeder in before lunch.",
            "Corta la corriente ahora.",
        ]
        for sample in titoSamples {
            let line = SpanishTranslatorAPI.titoDialectRewrite(sample)
            assertTitoHitsProfanityCeiling(line)
            XCTAssertFalse(line.lowercased().contains(sample.lowercased()), sample)
        }
        // A2: Tito has no .free template. Unmatched text is empty so callers use the translation.
        XCTAssertEqual(
            SpanishTranslatorAPI.titoDialectRewrite("Bring the torque wrench over here."),
            ""
        )
        // hold + breaker is two intents, so the guard refuses a template (A2 empty, not a free line).
        XCTAssertEqual(
            SpanishTranslatorAPI.titoDialectRewrite("Hold this breaker."),
            ""
        )
        XCTAssertTrue(SpanishTranslatorAPI.titoDialectRewrite("Hand me that conduit.").lowercased().contains("conduit"))
        XCTAssertTrue(SpanishTranslatorAPI.titoDialectRewrite("Move the ladder.").lowercased().contains("escalera"))
        XCTAssertTrue(SpanishTranslatorAPI.titoDialectRewrite("We need more wire.").lowercased().contains("cable")
            || SpanishTranslatorAPI.titoDialectRewrite("We need more wire.").lowercased().contains("alambre"))
        let hostile = SpanishTranslatorAPI.titoDialectRewrite("Shut up you idiot and kill the damn power.")
        assertTitoHitsProfanityCeiling(hostile)
        XCTAssertTrue(hostile.lowercased().contains("corriente"))
        XCTAssertFalse(hostile.lowercased().contains("idiot"))
        XCTAssertFalse(hostile.lowercased().contains("damn"))
        XCTAssertFalse(hostile.lowercased().contains("shut"))
        let slur = SpanishTranslatorAPI.titoDialectRewrite("you spic kill the power")
        assertTitoHitsProfanityCeiling(slur)
        XCTAssertFalse(slur.lowercased().contains("spic"))
        XCTAssertTrue(slur.lowercased().contains("corriente"))
        let onlyInsult = SpanishTranslatorAPI.titoDialectRewrite("fuck you")
        assertTitoHitsProfanityCeiling(onlyInsult)
        XCTAssertFalse(onlyInsult.lowercased().contains("fuck"))
        let others = [
            SpanishTranslatorAPI.bodieDialectRewrite("Kill the power."),
            SpanishTranslatorAPI.junieDialectRewrite("Kill the power."),
            SpanishTranslatorAPI.pearlWarmRewrite("Kill the power."),
            SpanishTranslatorAPI.sloaneCorporateRewrite("Kill the power."),
        ].joined(separator: " ").lowercased()
        for word in ["coño", "carajo", "mierda", "pinga", "joder", "cabrón", "puta"] {
            XCTAssertFalse(others.contains(word), word)
        }
        let chrome = (
            CrewTalkMember.titoSolano.displayName + " "
            + CrewTalkMember.titoSolano.blurb + " "
            + (ToolHowItWorksCatalog.copy(forToolID: "spanishTranslator")?.summary ?? "") + " "
            + SpanishTranslatorAPI.disclaimer
        ).lowercased()
        for word in ["coño", "carajo", "mierda", "pinga", "joder", "cabrón", "puta", "profanity", "smart-ass", "comedy", "stoner"] {
            XCTAssertFalse(chrome.contains(word), word)
        }
        let junieLine = SpanishTranslatorAPI.lineForCrew(crew: .juniePell, english: "Kill the power.", spanish: "Corta la corriente.", fallback: "nope")
        XCTAssertNotEqual(junieLine.lowercased(), "kill the power.")
        XCTAssertTrue(junieLine.lowercased().contains("power"))
        XCTAssertFalse(junieLine.lowercased().contains("kill"))
        let bodieHello = SpanishTranslatorAPI.lineForCrew(crew: .bodieHale, english: "  ", spanish: "Hola", fallback: "Hola")
        XCTAssertNotEqual(bodieHello, "Hola")
        XCTAssertTrue(bodieHello.lowercased().contains("hey") || bodieHello.lowercased().contains("good"))
        let pearlBody = SpanishTranslatorAPI.speakRequestBody(text: "Kill the power.", voiceMode: .clean, crew: .pearl)
        XCTAssertEqual(pearlBody["voice"] as? String, "xDnrPZyqSbomyfOcnNpu")
        XCTAssertEqual(pearlBody["model"] as? String, "eleven_v3")
        XCTAssertEqual(pearlBody["language"] as? String, "en")
        let kill = SpanishTranslatorAPI.pearlWarmRewrite("Kill the power.")
        XCTAssertFalse(CrewDialectRewrite.fold(kill).contains("kill the power"))
        XCTAssertFalse(kill.lowercased().hasPrefix("would you please"))
        XCTAssertTrue(kill.lowercased().contains("power"))
        XCTAssertFalse(kill.lowercased().contains("kill"))
        XCTAssertEqual(
            SpanishTranslatorAPI.lineForCrew(crew: .pearl, english: "Kill the power.", spanish: "Corta la corriente.", fallback: "nope"),
            kill
        )
        let conduit = SpanishTranslatorAPI.pearlWarmRewrite("Hand me that conduit.")
        XCTAssertTrue(conduit.lowercased().contains("conduit"))
        XCTAssertFalse(CrewDialectRewrite.fold(conduit).contains("hand me that conduit"))
        let ladder = SpanishTranslatorAPI.pearlWarmRewrite("Move the ladder.")
        XCTAssertTrue(ladder.lowercased().contains("ladder"))
        XCTAssertFalse(CrewDialectRewrite.fold(ladder).contains("move the ladder"))
        XCTAssertTrue(SpanishTranslatorAPI.pearlWarmRewrite("Watch your head.").lowercased().contains("head"))
        let generic = SpanishTranslatorAPI.pearlWarmRewrite("Hold this for a second.")
        XCTAssertTrue(generic.lowercased().contains("hold this"))
        // Pearl frames rotate; this ask lands on "Could you … for me?" and may omit "please".
        let warmed = (
            kill + " " + SpanishTranslatorAPI.pearlWarmRewrite("Who left this mess?") + " " + CrewTalkMember.pearl.blurb
        ).lowercased()
        XCTAssertFalse(warmed.contains("comedy"))
        XCTAssertFalse(warmed.contains("stoner"))
        XCTAssertFalse(warmed.contains("smart-ass"))
        XCTAssertFalse(warmed.contains("florida"))
        XCTAssertEqual(
            SpanishTranslatorAPI.lineForCrew(crew: .pearl, english: "  ", spanish: "Hola", fallback: "Move the ladder."),
            ladder
        )
        XCTAssertFalse(ladder.lowercased().contains("hola"))
        XCTAssertEqual(CrewTalkMember.parse("Sloane Merritt"), .sloaneMerritt)
        XCTAssertEqual(CrewTalkMember.parse("sloane"), .sloaneMerritt)
        XCTAssertEqual(CrewTalkMember.sloaneMerritt.displayName, "Sloane Merritt")
        XCTAssertEqual(CrewTalkMember.sloaneMerritt.voiceID, "qMmZtYs7EKOOIm0u211n")
        XCTAssertEqual(CrewTalkMember.sloaneMerritt.speakLanguage, "en")
        XCTAssertEqual(CrewTalkMember.sloaneMerritt.portraitAssetName, "crewSloaneMerritt")
        XCTAssertEqual(CrewTalkMember.sloaneMerritt.talkAssetName, "crewSloaneMerrittTalk")
        XCTAssertTrue(CrewTalkMember.sloaneMerritt.prefersFemaleDeviceVoice)
        XCTAssertEqual(
            CrewTalkMember.sloaneMerritt.blurb,
            "A polished HR lead who turns a blunt ask into a meeting."
        )
        let sloaneBody = SpanishTranslatorAPI.speakRequestBody(
            text: "Stop talking and get that feeder in before lunch.",
            voiceMode: .clean,
            crew: .sloaneMerritt
        )
        XCTAssertEqual(sloaneBody["voice"] as? String, "qMmZtYs7EKOOIm0u211n")
        XCTAssertEqual(sloaneBody["model"] as? String, "eleven_v3")
        XCTAssertEqual(sloaneBody["language"] as? String, "en")
        let feeder = SpanishTranslatorAPI.sloaneCorporateRewrite(
            "Stop talking and get that feeder in before lunch."
        )
        XCTAssertEqual(
            feeder,
            "Team, I want to circle back on landing the feeder before lunch. I'll piggyback with leadership so they hear it was you."
        )
        XCTAssertTrue(feeder.lowercased().contains("circle back"))
        XCTAssertTrue(feeder.lowercased().contains("piggyback"))
        // Feeder known-string is the new two-line meeting-speak (no leftover "align"/"offline").
        XCTAssertTrue(feeder.lowercased().contains("feeder"))
        XCTAssertEqual(
            SpanishTranslatorAPI.lineForCrew(
                crew: .sloaneMerritt,
                english: "Stop talking and get that feeder in before lunch.",
                spanish: "Corta la corriente.",
                fallback: "nope"
            ),
            feeder
        )
        let genericSloane = SpanishTranslatorAPI.sloaneCorporateRewrite("Hold this for a second.")
        XCTAssertFalse(genericSloane.lowercased().contains("hold this for a second"))
        XCTAssertTrue(genericSloane.lowercased().contains("hold"))
        let sloaneHostile = SpanishTranslatorAPI.sloaneCorporateRewrite("Shut up you idiot and kill the damn power.")
        XCTAssertFalse(sloaneHostile.lowercased().contains("idiot"))
        XCTAssertFalse(sloaneHostile.lowercased().contains("shut up"))
        XCTAssertFalse(sloaneHostile.lowercased().contains("damn"))
        XCTAssertTrue(sloaneHostile.lowercased().contains("power"))
        XCTAssertNotEqual(sloaneHostile.lowercased().filter { !$0.isWhitespace }, "shutupyouidiotandkillthedamnpower.")
        let jargon = [
            "north star", "flywheel", "paradigm shift", "synergy", "move the needle",
            "boil the ocean", "low-hanging fruit", "pivot", "touch base", "ping",
            "offline", "circle back", "bifurcate", "bandwidth", "on my radar",
            "in the loop", "hard stop", "piggyback",
        ]
        let samples = [
            "Hold this for a second.",
            "Shut up you idiot and kill the damn power.",
            "We are out of staples.",
            "The panel is buzzing.",
            "Bring the torque wrench.",
            "Tell them the inspection moved.",
            "Leave the breaker off.",
            "Call me when the lift is free.",
        ].map { SpanishTranslatorAPI.sloaneCorporateRewrite($0).lowercased() }
        let hit = Set(jargon.filter { term in samples.contains { $0.contains(term) } })
        XCTAssertGreaterThanOrEqual(hit.count, 6, "Sloane should rotate a wide jargon bank, hit \(hit)")
        XCTAssertGreaterThanOrEqual(Set(samples).count, 4)
        let junieHostile = SpanishTranslatorAPI.junieDialectRewrite("Shut up you idiot and kill the damn power.")
        XCTAssertFalse(junieHostile.lowercased().contains("idiot"))
        XCTAssertFalse(junieHostile.lowercased().contains("damn"))
        XCTAssertNotEqual(junieHostile.lowercased(), "shut up you idiot and kill the damn power.")
        let bodieLine = SpanishTranslatorAPI.bodieDialectRewrite("Kill the power.")
        XCTAssertTrue(bodieLine.lowercased().contains("kill"))
        XCTAssertTrue(bodieLine.lowercased().contains("power"))
        XCTAssertFalse(bodieLine.lowercased().contains("kill the power"))
        let pearlHostile = SpanishTranslatorAPI.pearlWarmRewrite("Shut up you idiot and kill the damn power.")
        XCTAssertFalse(pearlHostile.lowercased().contains("idiot"))
        XCTAssertFalse(pearlHostile.lowercased().contains("shut"))
        XCTAssertTrue(pearlHostile.lowercased().contains("please") || pearlHostile.lowercased().contains("would you"))
        let corporate = (
            feeder + " " + genericSloane + " " + sloaneHostile + " " + CrewTalkMember.sloaneMerritt.blurb
        ).lowercased()
        XCTAssertFalse(corporate.contains("comedy"))
        XCTAssertFalse(corporate.contains("stoner"))
        XCTAssertFalse(corporate.contains("smart-ass"))
        XCTAssertFalse(corporate.contains("florida"))
        XCTAssertFalse(corporate.contains("profanity"))
        XCTAssertEqual(
            SpanishTranslatorAPI.lineForCrew(
                crew: .sloaneMerritt,
                english: "  ",
                spanish: "Hola",
                fallback: "Kill the power."
            ),
            SpanishTranslatorAPI.sloaneCorporateRewrite("Kill the power.")
        )
    }



    func testSpeakRequestBodyLanguageFollowsDirectionNotOnlyCrew() throws {
        let pearlES = SpanishTranslatorAPI.speakRequestBody(
            text: "Corta la corriente.",
            voiceMode: .jobsite,
            language: "es",
            crew: .pearl
        )
        XCTAssertEqual(pearlES["voice"] as? String, CrewTalkMember.pearl.voiceID)
        XCTAssertEqual(pearlES["language"] as? String, "es")
        let pearlDefault = SpanishTranslatorAPI.speakRequestBody(
            text: "Cut the power.",
            voiceMode: .clean,
            crew: .pearl
        )
        XCTAssertEqual(pearlDefault["language"] as? String, "en")
        let titoEN = SpanishTranslatorAPI.speakRequestBody(
            text: "Cut the power.",
            voiceMode: .jobsite,
            language: "en",
            crew: .titoSolano
        )
        XCTAssertEqual(titoEN["language"] as? String, "en")
        XCTAssertEqual(titoEN["voice"] as? String, CrewTalkMember.titoSolano.voiceID)
    }

    func testDialectRewriteNoStockOpenerGlueAndRequestSurvives() {
        let pearl = SpanishTranslatorAPI.pearlWarmRewrite("Hi I need you to clean up all these racks")
        XCTAssertFalse(pearl.lowercased().contains("would you please hi"))
        XCTAssertFalse(pearl.lowercased().hasPrefix("would you please hi"))
        XCTAssertTrue(pearl.lowercased().contains("rack"))
        XCTAssertTrue(pearl.lowercased().contains("clean"))
        XCTAssertNotEqual(pearl.lowercased(), "hi i need you to clean up all these racks")
        XCTAssertNotEqual(
            pearl.lowercased().replacingOccurrences(of: "?", with: ""),
            "would you please hi i need you to clean up all these racks"
        )

        let bodie = SpanishTranslatorAPI.bodieDialectRewrite("Hi I need you to clean up all these racks")
        XCTAssertFalse(bodie.lowercased().contains("hi i need you"))
        XCTAssertTrue(bodie.lowercased().contains("rack") || bodie.lowercased().contains("clean"))

        let junie = SpanishTranslatorAPI.junieDialectRewrite("Hi I need you to clean up all these racks")
        XCTAssertFalse(junie.lowercased().contains("hi i need you"))
        XCTAssertTrue(junie.lowercased().contains("rack") || junie.lowercased().contains("clean"))

        let tito = SpanishTranslatorAPI.titoDialectRewrite("Hi I need you to clean up all these racks")
        XCTAssertFalse(tito.lowercased().contains("hi i need"))
        XCTAssertTrue(tito.lowercased().contains("rack"))

        let sloane = SpanishTranslatorAPI.sloaneCorporateRewrite("Hi I need you to clean up all these racks")
        XCTAssertFalse(sloane.lowercased().contains("hi i need you to clean up all these racks"))
        XCTAssertTrue(sloane.lowercased().contains("rack"))

        let praise = "You are so good at this"
        for line in [
            SpanishTranslatorAPI.bodieDialectRewrite(praise),
            SpanishTranslatorAPI.junieDialectRewrite(praise),
            SpanishTranslatorAPI.pearlWarmRewrite(praise),
            SpanishTranslatorAPI.sloaneCorporateRewrite(praise),
            SpanishTranslatorAPI.titoDialectRewrite(praise),
        ] {
            let folded = CrewDialectRewrite.fold(line)
            XCTAssertFalse(folded.contains(CrewDialectRewrite.fold(praise)), line)
            XCTAssertFalse(folded.contains("im fixin to " + CrewDialectRewrite.fold(praise)), line)
            XCTAssertFalse(folded.contains("would you please " + CrewDialectRewrite.fold(praise)), line)
            XCTAssertFalse(folded.hasPrefix("im fixin to"), line)
            XCTAssertFalse(folded.hasPrefix("would you please"), line)
        }
        XCTAssertTrue(SpanishTranslatorAPI.junieDialectRewrite(praise).lowercased().contains("frog hair"))
        XCTAssertTrue(SpanishTranslatorAPI.pearlWarmRewrite(praise).lowercased().contains("gift"))
        XCTAssertTrue(SpanishTranslatorAPI.bodieDialectRewrite(praise).lowercased().contains("natural"))
        XCTAssertTrue(SpanishTranslatorAPI.sloaneCorporateRewrite(praise).lowercased().contains("strong")
            || SpanishTranslatorAPI.sloaneCorporateRewrite(praise).lowercased().contains("circle"))
        assertTitoHitsProfanityCeiling(SpanishTranslatorAPI.titoDialectRewrite(praise))
        // Meeting-speak, two sentences.
        let sentenceEnds = sloane.filter { ".!?".contains($0) }.count
        XCTAssertLessThanOrEqual(sentenceEnds, 2)
        XCTAssertGreaterThanOrEqual(sentenceEnds, 1)
    }

    func testSloaneMeetingSpeakNoInsultEchoTwoLines() {
        let hostile = SpanishTranslatorAPI.sloaneCorporateRewrite("Shut up you idiot and kill the damn power.")
        XCTAssertFalse(hostile.lowercased().contains("idiot"))
        XCTAssertFalse(hostile.lowercased().contains("shut up"))
        XCTAssertFalse(hostile.lowercased().contains("damn"))
        XCTAssertFalse(hostile.lowercased().contains("kill the damn"))
        XCTAssertTrue(hostile.lowercased().contains("power") || hostile.lowercased().contains("circle"))
        let ends = hostile.filter { ".!?".contains($0) }.count
        XCTAssertLessThanOrEqual(ends, 2)
        // Must not echo the insult string.
        XCTAssertNotEqual(
            hostile.lowercased().filter { !$0.isWhitespace },
            "shutupyouidiotandkillthedamnpower."
        )
    }

    func testDockSpokenAnswerIsOtherLanguageNotEnglishDialect() {
        let english = "Kill the power."
        let spanish = "Corta la corriente."
        let pearlSpoken = SpanishTranslatorAPI.spokenAnswerForDock(
            crew: .pearl,
            direction: .englishToSpanish,
            english: english,
            spanish: spanish,
            fallback: english
        )
        XCTAssertEqual(pearlSpoken, spanish)
        let pearlHelper = SpanishTranslatorAPI.dialectHelperLine(
            crew: .pearl,
            direction: .englishToSpanish,
            english: english,
            spanish: spanish,
            fallback: english
        )
        XCTAssertEqual(pearlHelper, SpanishTranslatorAPI.pearlWarmRewrite(english))
        XCTAssertNotEqual(pearlHelper, pearlSpoken)

        let bodieSpoken = SpanishTranslatorAPI.spokenAnswerForDock(
            crew: .bodieHale,
            direction: .englishToSpanish,
            english: english,
            spanish: spanish,
            fallback: english
        )
        XCTAssertEqual(bodieSpoken, spanish)

        let esToEn = SpanishTranslatorAPI.spokenAnswerForDock(
            crew: .juniePell,
            direction: .spanishToEnglish,
            english: "Cut the power.",
            spanish: "Corta la corriente.",
            fallback: "Corta la corriente."
        )
        XCTAssertEqual(esToEn, "Cut the power.")

        let titoSpoken = SpanishTranslatorAPI.spokenAnswerForDock(
            crew: .titoSolano,
            direction: .englishToSpanish,
            english: english,
            spanish: spanish,
            fallback: english
        )
        XCTAssertNotEqual(titoSpoken, english)
        XCTAssertTrue(titoSpoken.lowercased().contains("corriente") || titoSpoken.lowercased().contains("coño") || titoSpoken.lowercased().contains("cono"))
        XCTAssertEqual(
            SpanishTranslatorAPI.dialectHelperLine(
                crew: .titoSolano,
                direction: .englishToSpanish,
                english: english,
                spanish: spanish,
                fallback: english
            ),
            ""
        )
        XCTAssertEqual(SpanishTranslatorAPI.speakLanguageForDirection(.englishToSpanish), "es")
        XCTAssertEqual(SpanishTranslatorAPI.speakLanguageForDirection(.spanishToEnglish), "en")

        let typed = "You are so good at this"
        let junieSpoken = SpanishTranslatorAPI.lineToSpeak(
            crew: .juniePell,
            direction: .englishToSpanish,
            english: typed,
            spanish: "",
            fallback: typed
        )
        XCTAssertEqual(
            junieSpoken,
            SpanishTranslatorAPI.dialectHelperLine(
                crew: .juniePell,
                direction: .englishToSpanish,
                english: typed,
                spanish: "",
                fallback: typed
            )
        )
        XCTAssertNotEqual(junieSpoken, typed)
        XCTAssertFalse(CrewDialectRewrite.fold(junieSpoken).contains(CrewDialectRewrite.fold(typed)))
        XCTAssertEqual(
            SpanishTranslatorAPI.speakLanguageForLineToSpeak(
                crew: .juniePell,
                direction: .englishToSpanish,
                english: typed,
                spanish: "",
                fallback: typed
            ),
            "en"
        )
        let junieWithSpanish = SpanishTranslatorAPI.lineToSpeak(
            crew: .juniePell,
            direction: .englishToSpanish,
            english: typed,
            spanish: "Eres muy bueno en esto.",
            fallback: typed
        )
        XCTAssertEqual(junieWithSpanish, SpanishTranslatorAPI.junieDialectRewrite(typed))
        XCTAssertNotEqual(junieWithSpanish, "Eres muy bueno en esto.")
        XCTAssertEqual(
            SpanishTranslatorAPI.speakLanguageForLineToSpeak(
                crew: .juniePell,
                direction: .englishToSpanish,
                english: typed,
                spanish: "Eres muy bueno en esto.",
                fallback: typed
            ),
            "en"
        )
        let titoLineToSpeak = SpanishTranslatorAPI.lineToSpeak(
            crew: .titoSolano,
            direction: .englishToSpanish,
            english: typed,
            spanish: "",
            fallback: typed
        )
        XCTAssertNotEqual(titoLineToSpeak, typed)
        XCTAssertFalse(CrewDialectRewrite.fold(titoLineToSpeak).contains(CrewDialectRewrite.fold(typed)))
        XCTAssertEqual(
            SpanishTranslatorAPI.speakLanguageForLineToSpeak(
                crew: .titoSolano,
                direction: .englishToSpanish,
                english: typed,
                spanish: "",
                fallback: typed
            ),
            "es"
        )
        XCTAssertEqual(CrewTalkMember.pearl.firstName, "Pearl")
        XCTAssertEqual(CrewTalkMember.sloaneMerritt.firstName, "Sloane")
        XCTAssertEqual(CrewTalkMember.bodieHale.firstName, "Bodie")
    }

    private func assertTitoHitsProfanityCeiling(_ line: String, file: StaticString = #filePath, lineNumber: UInt = #line) {
        let folded = line.folding(options: .diacriticInsensitive, locale: Locale(identifier: "es")).lowercased()
        let markers = ["cono", "carajo", "mierda", "pinga", "joder", "cabron", "puta", "cojones", "me cago", "singao", "guanajo", "estupido", "mamalanga"]
        let hits = markers.filter { folded.contains($0) }
        XCTAssertGreaterThanOrEqual(hits.count, 2, "Tito line should hit the profanity ceiling, got \(line)", file: file, line: lineNumber)
        let banned = ["nigger", "nigga", "spic", "chink", "kike", "faggot", "wetback", "retard"]
        for word in banned {
            XCTAssertFalse(folded.contains(word), file: file, line: lineNumber)
        }
    }


    func testBodieVoiceKeepsTheAskAndStripsLaughTagsForDisplay() throws {
        XCTAssertEqual(
            CrewTalkMember.bodieHale.blurb,
            "Laid-back California stoner buddy. Slow, raspy, and always laughing."
        )
        XCTAssertEqual(CrewTalkMember.bodieHale.appleRateFactor, 0.86)
        XCTAssertEqual(CrewTalkMember.bodieHale.applePitchMultiplier, 0.92)

        let samples: [(String, String)] = [
            ("Kill the power.", "power"),
            ("Hand me that conduit.", "conduit"),
            ("Move the ladder.", "ladder"),
            ("Watch your head.", "head"),
            ("We need more wire.", "wire"),
            ("Someone left this mess.", "mess"),
            ("Land that feeder before lunch.", "feeder"),
            ("Leave the breaker alone.", "breaker"),
            ("Clean up all these racks.", "rack"),
            ("Hold this for a second.", "hold"),
            ("You are so good at this.", "natural"),
            ("Hey", "hey"),
            ("Bring the drill to the truck", "drill"),
        ]
        let tag = #"\[[^\]]{1,24}\]"#
        var laughing = 0
        for (raw, ask) in samples {
            let line = SpanishTranslatorAPI.bodieDialectRewrite(raw)
            XCTAssertTrue(line.lowercased().contains(ask), "\(raw) -> \(line)")
            XCTAssertLessThan(line.count, 200, line)
            var tagCount = 0
            var rest = line.startIndex..<line.endIndex
            while let found = line.range(of: tag, options: .regularExpression, range: rest) {
                tagCount += 1
                rest = found.upperBound..<line.endIndex
            }
            XCTAssertLessThanOrEqual(tagCount, 2, line)
            if tagCount > 0 { laughing += 1 }
            let shown = CrewDialectRewrite.displayText(line)
            XCTAssertFalse(shown.contains("["), shown)
            XCTAssertFalse(shown.contains("]"), shown)
            XCTAssertFalse(shown.contains("  "), shown)
            XCTAssertTrue(shown.lowercased().contains(ask), shown)
        }
        XCTAssertGreaterThanOrEqual(laughing, samples.count / 2)

        let cut = SpanishTranslatorAPI.bodieDialectRewrite("Kill the power.")
        let power = try XCTUnwrap(cut.range(of: "power"))
        let laugh = try XCTUnwrap(cut.range(of: "["))
        XCTAssertGreaterThanOrEqual(laugh.lowerBound, power.upperBound, cut)
        XCTAssertFalse(CrewDialectRewrite.displayText(cut).contains("chuckles"))

        let rejected = SpanishTranslatorAPI.bodieDialectRewrite("Don't kill the power")
        XCTAssertFalse(rejected.lowercased().contains("kill"), rejected)
        XCTAssertTrue(rejected.contains("[chuckles]"), rejected)
        XCTAssertFalse(CrewDialectRewrite.displayText(rejected).contains("["))
    }


    /// A2: unmatched Tito is empty. Dock and Speak must use the API Spanish
    /// so finish-after-draft leaves `.translating` instead of hanging.
    func testTitoFreeTextDockAndSpeakUseTranslationAndLeaveTranslating() {
        let english = "Bring the drill to the truck"
        let spanish = "Trae el taladro al camión."
        XCTAssertEqual(CrewDialectRewrite.tito(english), "")
        XCTAssertEqual(CrewRewriteGuard.intent(english), .free)

        let dock = SpanishTranslatorAPI.spokenAnswerForDock(
            crew: .titoSolano,
            direction: .englishToSpanish,
            english: english,
            spanish: spanish,
            fallback: english
        )
        XCTAssertEqual(dock, spanish)

        let speak = SpanishTranslatorAPI.lineToSpeak(
            crew: .titoSolano,
            direction: .englishToSpanish,
            english: english,
            spanish: spanish,
            fallback: english
        )
        XCTAssertEqual(speak, spanish)

        // Translation only on the fallback slot (draft.translation) still speaks it.
        let fromFallback = SpanishTranslatorAPI.lineToSpeak(
            crew: .titoSolano,
            direction: .englishToSpanish,
            english: english,
            spanish: "",
            fallback: spanish
        )
        XCTAssertEqual(fromFallback, spanish)

        let finish = SpanishTranslatorAPI.finishSpeakAfterDraft(
            crew: .titoSolano,
            direction: .englishToSpanish,
            english: english,
            spanish: spanish,
            draftTranslation: spanish
        )
        guard case .speak(let line) = finish else {
            return XCTFail("free-text Tito must leave translating and speak the translation")
        }
        XCTAssertEqual(line, spanish)

        let nothingToSay = SpanishTranslatorAPI.finishSpeakAfterDraft(
            crew: .titoSolano,
            direction: .englishToSpanish,
            english: english,
            spanish: "",
            draftTranslation: ""
        )
        XCTAssertEqual(nothingToSay, .ready)
    }

    func testTitoKeywordStillUsesCubanRewriteNotAPISpanish() {
        let english = "Kill the power."
        let spanish = "Corta la corriente."
        let rewrite = CrewDialectRewrite.tito(english)
        XCTAssertFalse(rewrite.isEmpty)
        XCTAssertNotEqual(rewrite, spanish)

        let dock = SpanishTranslatorAPI.spokenAnswerForDock(
            crew: .titoSolano,
            direction: .englishToSpanish,
            english: english,
            spanish: spanish,
            fallback: english
        )
        XCTAssertEqual(dock, rewrite)

        let speak = SpanishTranslatorAPI.lineToSpeak(
            crew: .titoSolano,
            direction: .englishToSpanish,
            english: english,
            spanish: spanish,
            fallback: english
        )
        XCTAssertEqual(speak, rewrite)

        let finish = SpanishTranslatorAPI.finishSpeakAfterDraft(
            crew: .titoSolano,
            direction: .englishToSpanish,
            english: english,
            spanish: spanish,
            draftTranslation: spanish
        )
        XCTAssertEqual(finish, .speak(rewrite))
    }

    /// Regression: Lupita answered every question, negation, and long sentence with one
    /// canned line, so recorded speech never seemed to be understood.
    func testLupitaSpeaksTheRealTranslationWhenNoTemplateMatches() {
        let cases: [(english: String, spanish: String)] = [
            ("Bring the drill to the truck", "Trae el taladro al camión."),
            ("Where is the panel for the second floor?", "¿Dónde está el panel del segundo piso?"),
            ("Don't touch that wire", "No toques ese cable."),
            ("We need to finish the rough in on the third floor before the inspector shows up tomorrow morning",
             "Hay que terminar la instalación del tercer piso antes de que llegue el inspector mañana."),
        ]
        var spoken = Set<String>()
        for item in cases {
            XCTAssertEqual(CrewDialectRewrite.lupita(item.english), "", item.english)
            let dock = SpanishTranslatorAPI.spokenAnswerForDock(
                crew: .lupitaReyes,
                direction: .englishToSpanish,
                english: item.english,
                spanish: item.spanish,
                fallback: item.english
            )
            XCTAssertEqual(dock, item.spanish)
            let line = SpanishTranslatorAPI.lineToSpeak(
                crew: .lupitaReyes,
                direction: .englishToSpanish,
                english: item.english,
                spanish: item.spanish,
                fallback: item.english
            )
            XCTAssertEqual(line, item.spanish)
            spoken.insert(line)
        }
        XCTAssertEqual(spoken.count, cases.count, "different speech must give different lines")
    }

    /// Before any Spanish exists (typed but not translated, or translate failed) a
    /// Spanish voice must stay silent, not be handed the raw English line.
    func testSpanishCrewNeverSpeaksRawEnglishBeforeATranslationExists() {
        let english = "Bring the drill to the truck"
        for crew in [CrewTalkMember.lupitaReyes, .titoSolano] {
            let fallback = SpanishTranslatorAPI.dockFallbackLine(crew: crew, typed: english)
            XCTAssertEqual(fallback, "", "\(crew)")
            XCTAssertEqual(
                SpanishTranslatorAPI.spokenAnswerForDock(
                    crew: crew, direction: .englishToSpanish, english: english, spanish: "", fallback: fallback
                ),
                "",
                "\(crew)"
            )
            XCTAssertEqual(
                SpanishTranslatorAPI.lineToSpeak(
                    crew: crew, direction: .englishToSpanish, english: english, spanish: "", fallback: fallback
                ),
                "",
                "\(crew)"
            )
        }
        // English voices keep the typed line as their fallback.
        XCTAssertEqual(SpanishTranslatorAPI.dockFallbackLine(crew: .bodieHale, typed: "hola"), "hola")
    }

    /// The Jobsite prompt is Cuban and requires hard profanity on every line, so it
    /// is only for Tito. Lupita asks for the clean register.
    func testLupitaTranslatesInCleanRegisterOthersKeepTheRequestedOne() {
        for requested in SpanishVoiceMode.allCases {
            XCTAssertEqual(SpanishTranslatorAPI.translateVoiceMode(requested: requested, crew: .lupitaReyes), .clean)
        }
        XCTAssertEqual(SpanishTranslatorAPI.translateVoiceMode(requested: .jobsite, crew: .titoSolano), .jobsite)
        XCTAssertEqual(SpanishTranslatorAPI.translateVoiceMode(requested: .clean, crew: .titoSolano), .clean)
        XCTAssertEqual(SpanishTranslatorAPI.translateVoiceMode(requested: .jobsite, crew: .bodieHale), .jobsite)
    }

    func testBodieFreeTextUnchangedWhenTitoFallsBack() {
        let english = "Bring the drill to the truck"
        let spanish = "Trae el taladro al camión."

        let bodieRewrite = SpanishTranslatorAPI.bodieDialectRewrite(english)
        XCTAssertFalse(bodieRewrite.isEmpty)
        XCTAssertNotEqual(bodieRewrite, spanish)
        XCTAssertEqual(
            SpanishTranslatorAPI.spokenAnswerForDock(
                crew: .bodieHale,
                direction: .englishToSpanish,
                english: english,
                spanish: spanish,
                fallback: english
            ),
            spanish
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.lineToSpeak(
                crew: .bodieHale,
                direction: .englishToSpanish,
                english: english,
                spanish: spanish,
                fallback: english
            ),
            bodieRewrite
        )
    }



    func testSpanishToEnglishSpeaksTranslationNotPersonaLine() {
        let english = "Thanks, Trevor. You need anything from the store?"
        let spanish = "Gracias Trevor. ¿Necesitabas algo de la tienda?"
        for crew in [CrewTalkMember.bodieHale, .juniePell, .pearl, .sloaneMerritt, .humbertoArismendiEnglish, .dreLacey] {
            XCTAssertEqual(
                SpanishTranslatorAPI.lineToSpeak(crew: crew, direction: .spanishToEnglish, english: english, spanish: spanish, fallback: spanish),
                english, crew.rawValue
            )
            XCTAssertEqual(
                SpanishTranslatorAPI.speakLanguageForLineToSpeak(crew: crew, direction: .spanishToEnglish, english: english, spanish: spanish, fallback: spanish),
                "en", crew.rawValue
            )
        }
    }

    func testSpanishToEnglishRequestCarriesEnglishCrewOnly() throws {
        let body = SpanishTranslatorAPI.requestBody(text: "Hola", sourceLanguage: "es", targetLanguage: "en", crew: .pearl)
        XCTAssertEqual(body["crew"] as? String, "pearl")
        let tito = SpanishTranslatorAPI.requestBody(text: "Hi", crew: .titoSolano)
        XCTAssertNil(tito["crew"])
        XCTAssertNil(SpanishTranslatorAPI.requestBody(text: "Hi")["crew"])
    }

    func testSpanishToEnglishHasNoStockHelperLine() {
        for crew in [CrewTalkMember.bodieHale, .juniePell, .pearl, .sloaneMerritt, .humbertoArismendiEnglish, .dreLacey] {
            XCTAssertEqual(
                SpanishTranslatorAPI.dialectHelperLine(crew: crew, direction: .spanishToEnglish, english: "Thanks, Trevor.", spanish: "Gracias Trevor.", fallback: "Gracias Trevor."),
                "", crew.rawValue
            )
        }
    }
    func testHumbertoSpeaksBothDirectionsAsOnePerson() {
        let es = CrewTalkMember.humbertoArismendi
        let en = CrewTalkMember.humbertoArismendiEnglish
        for h in [es, en] {
            XCTAssertEqual(h.displayName, "Humberto Arismendi")
            XCTAssertEqual(h.firstName, "Humberto")
            XCTAssertEqual(h.voiceID, "IvXILleF0UhlyqiuUo87")
            XCTAssertEqual(h.portraitAssetName, "crewHumbertoArismendi")
            XCTAssertEqual(h.talkAssetName, "crewHumbertoArismendiTalk")
            XCTAssertFalse(h.prefersFemaleDeviceVoice)
            XCTAssertTrue(h.isReleased)
            XCTAssertTrue(h.blurb.contains("Venezuelan"))
        }
        XCTAssertEqual(es.speakLanguage, "es")
        XCTAssertEqual(en.speakLanguage, "en")
        XCTAssertTrue(CrewTalkMember.roster(for: .englishToSpanish).contains(es))
        XCTAssertFalse(CrewTalkMember.roster(for: .englishToSpanish).contains(en))
        XCTAssertTrue(CrewTalkMember.roster(for: .spanishToEnglish).contains(en))
        XCTAssertFalse(CrewTalkMember.roster(for: .spanishToEnglish).contains(es))
        XCTAssertEqual(CrewTalkMember.parse("humberto"), es)
        XCTAssertEqual(CrewTalkMember.parse("Humberto Arismendi"), es)
        XCTAssertEqual(CrewTalkMember.parse(en.rawValue), en)
    }

    func testHumbertoRequestBodiesForEachDirection() {
        XCTAssertEqual(SpanishTranslatorAPI.translateVoiceMode(requested: .jobsite, crew: .humbertoArismendi), .clean)
        let enToEs = SpanishTranslatorAPI.requestBody(text: "Hand me the tape", crew: .humbertoArismendi)
        XCTAssertEqual(enToEs["crew"] as? String, "humbertoArismendi")
        let esToEn = SpanishTranslatorAPI.requestBody(text: "Hola", sourceLanguage: "es", targetLanguage: "en", crew: .humbertoArismendiEnglish)
        XCTAssertEqual(esToEn["crew"] as? String, "humbertoArismendiEnglish")
        XCTAssertNil(SpanishTranslatorAPI.requestBody(text: "Hi", crew: .titoSolano)["crew"])
    }

    func testHumbertoEnglishPersonaLineIsTheEnglishResult() {
        var draft = SpanishTranslationDraft(translation: "Bring more wire.", dialect: "english_jobsite")
        draft.personaLine = "My friend, please, we need more wire. Bring me a little more. Thank you."
        XCTAssertEqual(SpanishTranslatorAPI.englishResultLine(draft: draft, crew: .humbertoArismendiEnglish), draft.personaLine)
    }

    func testHumbertoNonverbalIsRareAndStripped() {
        TitoVoiceVariety.isEnabled = true
        defer { TitoVoiceVariety.isEnabled = false }
        let lines = (0..<400).map { "Por favor, páseme la cinta número \($0)." }
        let tagged = lines.map { TitoVoiceVariety.humberto($0) }.filter { $0.contains("[") }
        XCTAssertGreaterThan(tagged.count, 10)
        XCTAssertLessThan(tagged.count, 80)
        for line in tagged {
            XCTAssertTrue(line.hasSuffix("]"), "tag goes after the ask: \(line)")
            XCTAssertFalse(SpanishTranslatorAPI.displayText(line).contains("["))
        }
    }
    func testDreLaceyIsASpanishToEnglishHelper() {
        let dre = CrewTalkMember.dreLacey
        XCTAssertEqual(dre.displayName, "Dre Lacey")
        XCTAssertEqual(dre.firstName, "Dre")
        XCTAssertEqual(dre.voiceID, "MAPMuGNkK84YjEK5kMBn")
        XCTAssertEqual(dre.speakLanguage, "en")
        XCTAssertEqual(dre.portraitAssetName, "crewDreLacey")
        XCTAssertEqual(dre.talkAssetName, "crewDreLaceyTalk")
        XCTAssertTrue(dre.isReleased)
        XCTAssertEqual(CrewTalkMember.parse("dre"), .dreLacey)
        XCTAssertTrue(CrewTalkMember.roster(for: .spanishToEnglish).contains(dre))
        XCTAssertFalse(CrewTalkMember.roster(for: .englishToSpanish).contains(dre))
        let body = SpanishTranslatorAPI.requestBody(text: "Hola", sourceLanguage: "es", targetLanguage: "en", crew: dre)
        XCTAssertEqual(body["crew"] as? String, "dreLacey")
    }

    func testVernonCrandallIsAnEnglishOutputHelper() {
        let vernon = CrewTalkMember.vernonCrandall
        XCTAssertEqual(vernon.displayName, "Vernon Crandall")
        XCTAssertEqual(vernon.firstName, "Vernon")
        XCTAssertEqual(vernon.rawValue, "vernonCrandall")
        XCTAssertEqual(vernon.voiceID, "pqHfZKP75CvOlQylNhV4")
        XCTAssertEqual(vernon.speakLanguage, "en")
        XCTAssertEqual(vernon.portraitAssetName, "crewVernonCrandall")
        XCTAssertEqual(vernon.talkAssetName, "crewVernonCrandallTalk")
        XCTAssertEqual(vernon.blurb, "Rural Granville, NY (Slate Valley). Vulgar yet razor-sharp, erudite, and wildly articulate.")
        XCTAssertFalse(vernon.prefersFemaleDeviceVoice)
        XCTAssertEqual(vernon.appleRateFactor, 0.94, accuracy: 1e-6)
        XCTAssertEqual(vernon.applePitchMultiplier, 0.92, accuracy: 1e-6)
        XCTAssertTrue(vernon.isReleased)
        for alias in ["Vernon Crandall", "vernon", "granville", "VERNON_CRANDALL"] {
            XCTAssertEqual(CrewTalkMember.parse(alias), .vernonCrandall, alias)
        }
        XCTAssertTrue(CrewTalkMember.roster(for: .spanishToEnglish).contains(vernon))
        XCTAssertTrue(CrewTalkMember.roster(for: .frenchToEnglish).contains(vernon))
        XCTAssertFalse(CrewTalkMember.roster(for: .englishToSpanish).contains(vernon))
        XCTAssertFalse(CrewTalkMember.roster(for: .englishToFrench).contains(vernon))
        XCTAssertEqual(CrewTalkMember.defaultMember(for: .spanishToEnglish), .bodieHale)
        XCTAssertEqual(CrewTalkMember.defaultMember(for: .frenchToEnglish), .bodieHale)
        let body = SpanishTranslatorAPI.requestBody(text: "Hola", sourceLanguage: "es", targetLanguage: "en", crew: vernon)
        XCTAssertEqual(body["crew"] as? String, "vernonCrandall")
        let line = CrewDialectRewrite.rewrite(crew: vernon, raw: "Bring more wire")
        XCTAssertTrue(line.contains("wire"), line)
    }

    func testReneBoudreauxIsAnEnglishOutputHelper() {
        let rene = CrewTalkMember.reneBoudreaux
        XCTAssertEqual(rene.displayName, "Rene Boudreaux")
        XCTAssertEqual(rene.firstName, "Rene")
        XCTAssertEqual(rene.rawValue, "reneBoudreaux")
        XCTAssertEqual(rene.voiceID, "SHiZvifpX6NOyojATxRy")
        XCTAssertEqual(rene.speakLanguage, "en")
        XCTAssertEqual(rene.portraitAssetName, "crewReneBoudreaux")
        XCTAssertEqual(rene.talkAssetName, "crewReneBoudreauxTalk")
        XCTAssertEqual(rene.blurb, "New Orleans, LA (Ninth Ward & Westbank). Highly vulgar with authentic NOLA dialect.")
        XCTAssertFalse(rene.prefersFemaleDeviceVoice)
        XCTAssertEqual(rene.appleRateFactor, 0.95, accuracy: 1e-6)
        XCTAssertEqual(rene.applePitchMultiplier, 0.91, accuracy: 1e-6)
        XCTAssertTrue(rene.isReleased)
        for alias in ["Rene Boudreaux", "rene", "boudreaux", "nola", "new orleans", "yat", "RENE_BOUDREAUX"] {
            XCTAssertEqual(CrewTalkMember.parse(alias), .reneBoudreaux, alias)
        }
        XCTAssertTrue(CrewTalkMember.roster(for: .spanishToEnglish).contains(rene))
        XCTAssertTrue(CrewTalkMember.roster(for: .frenchToEnglish).contains(rene))
        XCTAssertFalse(CrewTalkMember.roster(for: .englishToSpanish).contains(rene))
        XCTAssertFalse(CrewTalkMember.roster(for: .englishToFrench).contains(rene))
        XCTAssertEqual(CrewTalkMember.defaultMember(for: .spanishToEnglish), .bodieHale)
        XCTAssertEqual(CrewTalkMember.defaultMember(for: .frenchToEnglish), .bodieHale)
        let body = SpanishTranslatorAPI.requestBody(text: "Hola", sourceLanguage: "es", targetLanguage: "en", crew: rene)
        XCTAssertEqual(body["crew"] as? String, "reneBoudreaux")
        let line = CrewDialectRewrite.rewrite(crew: rene, raw: "Bring more wire")
        XCTAssertTrue(line.contains("wire"), line)
        let lower = line.lowercased()
        for bad in ["mardi gras", "bourbon street", "who dat", "where y'at", "yeah you right", "swamp-ass"] {
            XCTAssertFalse(lower.contains(bad), "Rene should not use tourist cliché \(bad): \(line)")
        }
        let freeLine = CrewDialectRewrite.rewrite(crew: rene, raw: "Bring more tape")
        XCTAssertTrue(freeLine.lowercased().contains("tape"), freeLine)
    }

    func testDarleneGuidryIsAnEnglishOutputHelper() {
        let darlene = CrewTalkMember.darleneGuidry
        XCTAssertEqual(darlene.displayName, "Darlene Guidry")
        XCTAssertEqual(darlene.firstName, "Darlene")
        XCTAssertEqual(darlene.rawValue, "darleneGuidry")
        XCTAssertEqual(darlene.voiceID, "gKryUNZzRDpaLbPZPsQp")
        XCTAssertNotEqual(darlene.voiceID, "yvh7AEPIKjR3FJta17EZ")
        XCTAssertEqual(darlene.speakLanguage, "en")
        XCTAssertEqual(darlene.portraitAssetName, "crewDarleneGuidry")
        XCTAssertEqual(darlene.talkAssetName, "crewDarleneGuidryTalk")
        XCTAssertEqual(darlene.blurb, "New Orleans, LA (St. Claude & Bywater). Raspy, chain-smoking, cackling degenerate with a thick Yat accent.")
        XCTAssertTrue(darlene.prefersFemaleDeviceVoice)
        XCTAssertEqual(darlene.appleRateFactor, 0.97, accuracy: 1e-6)
        XCTAssertEqual(darlene.applePitchMultiplier, 0.96, accuracy: 1e-6)
        XCTAssertTrue(darlene.isReleased)
        for alias in ["Darlene Guidry", "darlene", "guidry", "st claude", "bywater", "DARLENE_GUIDRY"] {
            XCTAssertEqual(CrewTalkMember.parse(alias), .darleneGuidry, alias)
        }
        XCTAssertEqual(CrewTalkMember.parse("nola"), .reneBoudreaux)
        XCTAssertTrue(CrewTalkMember.roster(for: .spanishToEnglish).contains(darlene))
        XCTAssertTrue(CrewTalkMember.roster(for: .frenchToEnglish).contains(darlene))
        XCTAssertFalse(CrewTalkMember.roster(for: .englishToSpanish).contains(darlene))
        XCTAssertFalse(CrewTalkMember.roster(for: .englishToFrench).contains(darlene))
        XCTAssertEqual(CrewTalkMember.defaultMember(for: .spanishToEnglish), .bodieHale)
        XCTAssertEqual(CrewTalkMember.defaultMember(for: .frenchToEnglish), .bodieHale)
        let body = SpanishTranslatorAPI.requestBody(text: "Hola", sourceLanguage: "es", targetLanguage: "en", crew: darlene)
        XCTAssertEqual(body["crew"] as? String, "darleneGuidry")
        let line = CrewDialectRewrite.rewrite(crew: darlene, raw: "Bring more wire")
        XCTAssertTrue(line.contains("wire"), line)
        let lower = line.lowercased()
        for bad in ["mardi gras", "bourbon street", "who dat", "where y'at", "yeah you right", "swamp-ass"] {
            XCTAssertFalse(lower.contains(bad), "Darlene should not use tourist cliché \(bad): \(line)")
        }
    }

    func testGenerationHelpersAreSpanishToEnglishHelpers() {
        let expected: [(CrewTalkMember, String, String, String, String, String, String)] = [
            (.genZ, "Kaylee (Gen Z)", "Kaylee", "cgSgspJ2msm6clMCkdW9", "crewGenZ", "crewGenZTalk", "genZ"),
            (.millennial, "Tyler (Millennial)", "Tyler", "bIHbv24MWmeRgasZH58o", "crewMillennial", "crewMillennialTalk", "millennial"),
            (.genX, "Gary (Gen X)", "Gary", "CwhRBWXzGAHq8TQ4Fs17", "crewGenX", "crewGenXTalk", "genX"),
            (.genAlpha, "Jaxon (Gen Alpha)", "Jaxon", "TX3LPaxmHKxFdv7VOQHJ", "crewGenAlpha", "crewGenAlphaTalk", "genAlpha"),
        ]
        var voices = Set<String>()
        for (member, name, label, voice, portrait, talk, key) in expected {
            XCTAssertEqual(member.displayName, name)
            XCTAssertEqual(member.firstName, label, "the short name is the visible chip label")
            XCTAssertEqual(member.voiceID, voice)
            XCTAssertNotEqual(member.voiceID, "yvh7AEPIKjR3FJta17EZ")
            XCTAssertEqual(member.speakLanguage, "en")
            XCTAssertEqual(member.portraitAssetName, portrait)
            XCTAssertEqual(member.talkAssetName, talk)
            XCTAssertEqual(member.spriteSheetAssetName, portrait + "Sheet")
            XCTAssertTrue(member.isReleased)
            XCTAssertEqual(CrewTalkMember.parse(key), member)
            XCTAssertEqual(CrewTalkMember.parse(label), member)
            XCTAssertTrue(CrewTalkMember.roster(for: .spanishToEnglish).contains(member))
            XCTAssertFalse(CrewTalkMember.roster(for: .englishToSpanish).contains(member))
            XCTAssertFalse(member.blurb.lowercased().contains("comedy"))
            XCTAssertFalse(member.blurb.lowercased().contains("funny"))
            let body = SpanishTranslatorAPI.requestBody(text: "Hola", sourceLanguage: "es", targetLanguage: "en", crew: member)
            XCTAssertEqual(body["crew"] as? String, key)
            XCTAssertTrue(voices.insert(voice).inserted, "each generation has its own voice")
        }
        for existing in CrewTalkMember.allCases where ![.genZ, .millennial, .genX, .genAlpha].contains(existing) {
            XCTAssertFalse(voices.contains(existing.voiceID), "\(existing) already uses this voice")
        }
    }

    func testGenerationHelpersStayWorkplaceCleanAndKeepTheAsk() {
        let asks: [(String, String)] = [
            ("Kill the power.", "power"),
            ("Hand me that conduit.", "conduit"),
            ("Move the ladder.", "ladder"),
            ("We need more wire.", "wire"),
            ("Leave that breaker be.", "breaker"),
            ("Those racks are dirty.", "rack"),
        ]
        let banned = ["fuck", "shit", "damn", "hell", "bitch", "ass", "idiot", "comedy"]
        for crew in [CrewTalkMember.genZ, .millennial, .genX, .genAlpha] {
            var seen = Set<String>()
            for (ask, word) in asks {
                let line = CrewDialectRewrite.rewrite(crew: crew, raw: ask)
                let folded = CrewDialectRewrite.fold(line)
                XCTAssertTrue(folded.contains(word), "\(crew) dropped \(word): \(line)")
                XCTAssertFalse(folded.contains(CrewDialectRewrite.fold(ask)), "\(crew) echoed the raw line: \(line)")
                let allowedTags: Set<String> = ["[laughs]", "[chuckles]", "[sighs]"]
                let isSafetyAsk = ask == "Kill the power." || ask == "Leave that breaker be."
                if isSafetyAsk {
                    XCTAssertFalse(line.contains("["), "no audio tags on safety commands: \(line)")
                } else {
                    var start = line.startIndex
                    while let r = line.range(of: #"\[[^\]]{1,24}\]"#, options: .regularExpression, range: start..<line.endIndex) {
                        XCTAssertTrue(allowedTags.contains(String(line[r])), "unexpected tag in \(line)")
                        start = r.upperBound
                    }
                }
                XCTAssertFalse(SpanishTranslatorAPI.displayText(line).contains("["), "tags must be stripped on screen: \(line)")
                for bad in banned {
                    XCTAssertNil(folded.range(of: "\\b\(bad)\\b", options: .regularExpression), "\(crew): \(line)")
                }
                seen.insert(line)
            }
            XCTAssertEqual(seen.count, asks.count, "\(crew) has one line per ask, never a stock line")
        }
        // Each voice has its own markers.
        let genZWire = CrewDialectRewrite.fold(CrewDialectRewrite.rewrite(crew: .genZ, raw: "We need more wire."))
        XCTAssertTrue(genZWire.contains("lowkey") || genZWire.contains("no cap"))
        XCTAssertTrue(genZWire.contains("for real for real"))
        let millWire = CrewDialectRewrite.fold(CrewDialectRewrite.rewrite(crew: .millennial, raw: "We need more wire."))
        XCTAssertTrue(millWire.contains("literally"))
        XCTAssertTrue(millWire.contains("totes") || millWire.contains("i cant even") || millWire.contains("adulting"))
        let genXWire = CrewDialectRewrite.fold(CrewDialectRewrite.rewrite(crew: .genX, raw: "We need more wire."))
        XCTAssertTrue(genXWire.contains("whatever") || genXWire.contains("as if") || genXWire.contains("back in my day"))
        let alphaWire = CrewDialectRewrite.fold(CrewDialectRewrite.rewrite(crew: .genAlpha, raw: "We need more wire."))
        XCTAssertTrue(alphaWire.contains("ohio") || alphaWire.contains("sigma") || alphaWire.contains("aura"))
    }

    func testGenerationHelperKeepsUserSuppliedGyatt() {
        let raw = "Everyone keeps making gyatt comments around the workshop."
        for crew in [CrewTalkMember.genZ, .millennial, .genX, .genAlpha] {
            let line = CrewDialectRewrite.rewrite(crew: crew, raw: raw)
            let folded = CrewDialectRewrite.fold(line)
            XCTAssertTrue(folded.contains("gyatt"), "\(crew) dropped gyatt: \(line)")
            XCTAssertTrue(folded.contains("workshop") || folded.contains("comment"), "\(crew) dropped the ask: \(line)")
            XCTAssertFalse(line.lowercased().contains("say that one more time"), "\(crew) fell back: \(line)")
        }
    }

    func testGenerationHelperPersonaLineIsTheEnglishResult() {
        var draft = SpanishTranslationDraft(translation: "We need more wire.", dialect: "english_persona")
        draft.personaLine = "Lowkey, we need more wire over here, for real. Bet, thanks."
        XCTAssertEqual(SpanishTranslatorAPI.englishResultLine(draft: draft, crew: .genZ), draft.personaLine)
        draft.personaLine = nil
        XCTAssertEqual(SpanishTranslatorAPI.englishResultLine(draft: draft, crew: .genX), "We need more wire.")
    }

    private func tagRanges(_ line: String) -> [Range<String.Index>] {
        var out: [Range<String.Index>] = []
        var start = line.startIndex
        while let r = line.range(of: #"\[[^\]]{1,24}\]"#, options: .regularExpression, range: start..<line.endIndex) {
            out.append(r); start = r.upperBound
        }
        return out
    }

    func testDreEnergyTagsAboutOneInThreeMaxTwoStripped() {
        TitoVoiceVariety.isEnabled = true
        defer { TitoVoiceVariety.isEnabled = false }
        let allowed: Set<String> = ["[laughs]", "[excited]", "[shouting]", "[chuckles]", "[sighs]"]
        let outs = (0..<300).map { TitoVoiceVariety.dre("Ay, blood, grab cable \($0), hella quick. Fo shizzle, we finna be done.") }
        let tagged = outs.filter { !tagRanges($0).isEmpty }
        XCTAssertGreaterThan(tagged.count, 70)
        XCTAssertLessThan(tagged.count, 130)
        XCTAssertTrue(outs.contains { tagRanges($0).count == 2 })
        var sighs = 0, total = 0
        for out in tagged {
            let found = tagRanges(out)
            XCTAssertLessThanOrEqual(found.count, 2, out)
            XCTAssertEqual(found.first?.lowerBound, out.startIndex, out)
            for r in found {
                total += 1
                if out[r] == "[sighs]" { sighs += 1 }
                XCTAssertTrue(allowed.contains(String(out[r])), out)
                if r.lowerBound != out.startIndex {
                    let before = out[..<r.lowerBound].trimmingCharacters(in: .whitespaces)
                    XCTAssertTrue(".!?".contains(before.last ?? " "), out)
                }
            }
            XCTAssertFalse(SpanishTranslatorAPI.displayText(out).contains("["), out)
        }
        XCTAssertLessThan(sighs * 5, total, "[sighs] stays rare")
    }
    func testJunieTagsAboutOneInThreeStripped() {
        TitoVoiceVariety.isEnabled = true
        defer { TitoVoiceVariety.isEnabled = false }
        XCTAssertEqual(CrewTalkMember.juniePell.voiceID, "m2X69O7Xomk9219qo0Gy")
        let allowed: Set<String> = ["[cackles]", "[chuckles]", "[sighs]", "[clears throat]"]
        let outs = (0..<300).map { TitoVoiceVariety.junie("Sugar, tote me \($0) more wire. I'm fixin' to finish.") }
        let tagged = outs.filter { !tagRanges($0).isEmpty }
        XCTAssertGreaterThan(tagged.count, 70)
        XCTAssertLessThan(tagged.count, 130)
        for out in tagged {
            let found = tagRanges(out)
            XCTAssertLessThanOrEqual(found.count, 2, out)
            XCTAssertEqual(found.first?.lowerBound, out.startIndex, out)
            for r in found { XCTAssertTrue(allowed.contains(String(out[r])), out) }
            XCTAssertFalse(SpanishTranslatorAPI.displayText(out).contains("["), out)
        }
    }
}

/// Mathieu Tremblay (professional) and Steve Gagnon (vulgar): English → Montréal French.
final class MontrealFrenchCrewTests: XCTestCase {
    private let mathieu = CrewTalkMember.mathieuTremblay
    private let steve = CrewTalkMember.steveGagnon

    func testMemberIdentityAndVoice() {
        XCTAssertEqual(mathieu.displayName, "Mathieu Tremblay")
        XCTAssertEqual(mathieu.firstName, "Mathieu")
        XCTAssertEqual(mathieu.speakLanguage, "fr")
        XCTAssertTrue(mathieu.speaksTranslatedLanguage)
        XCTAssertTrue(mathieu.isReleased)
        XCTAssertEqual(mathieu.voiceID, "cCYjmrGZaI86GUJ7F2Nn")
        XCTAssertEqual(mathieu.portraitAssetName, "crewMathieuTremblay")
        XCTAssertEqual(mathieu.talkAssetName, "crewMathieuTremblayTalk")
        XCTAssertEqual(CrewTalkMember.parse("Mathieu Tremblay"), mathieu)
        XCTAssertEqual(CrewTalkMember.parse("mathieu"), mathieu)
        XCTAssertEqual(CrewTalkMember.parse("mathieuTremblay"), mathieu)
        let voices = CrewTalkMember.allCases.filter { $0 != mathieu }.map(\.voiceID)
        XCTAssertFalse(voices.contains(mathieu.voiceID), "his voice is his own")
        XCTAssertTrue(mathieu.blurb.lowercased().contains("professional"))
        for text in [mathieu.blurb, mathieu.displayName] {
            let folded = text.lowercased()
            for banned in ["poutine", "hockey", "maple", "syrup"] { XCTAssertFalse(folded.contains(banned)) }
        }
    }

    func testDirectionParsingAndRoster() {
        let direction = SpanishTranslateDirection.englishToFrench
        XCTAssertEqual(direction.uiLabel, "English → French")
        XCTAssertEqual(direction.compactLabel, "EN → FR")
        XCTAssertEqual(direction.sourceLanguage, "en")
        XCTAssertEqual(direction.targetLanguage, "fr")
        XCTAssertEqual(direction.speakLanguage, "fr")
        XCTAssertFalse(direction.listensInSpanish)
        XCTAssertEqual(SpanishTranslateDirection.parse("englishToFrench"), direction)
        XCTAssertEqual(SpanishTranslateDirection.parse("en-fr"), direction)
        XCTAssertEqual(SpanishTranslateDirection.parse("spanishToEnglish"), .spanishToEnglish)
        XCTAssertEqual(SpanishTranslateDirection.parse(nil), .englishToSpanish)
        XCTAssertEqual(SpanishTranslateDirection.parse("garbage"), .englishToSpanish)
        // Existing labels stay unchanged.
        XCTAssertEqual(SpanishTranslateDirection.englishToSpanish.uiLabel, "English → Spanish")
        XCTAssertEqual(SpanishTranslateDirection.spanishToEnglish.uiLabel, "Spanish → English")

        XCTAssertEqual(CrewTalkMember.roster(for: direction), [mathieu, steve])
        XCTAssertEqual(CrewTalkMember.defaultMember(for: direction), mathieu)
        for member in [mathieu, steve] {
            XCTAssertFalse(CrewTalkMember.roster(for: .englishToSpanish).contains(member))
            XCTAssertFalse(CrewTalkMember.roster(for: .spanishToEnglish).contains(member))
        }
        XCTAssertEqual(SpanishTranslatorAPI.speakLanguageForDirection(direction), "fr")
        XCTAssertEqual(SpanishTranslatorAPI.speakLanguageForDirection(.englishToSpanish), "es")
        XCTAssertEqual(SpanishTranslatorAPI.speakLanguageForDirection(.spanishToEnglish), "en")
        XCTAssertEqual(SpanishTranslatorAPI.quickPhrases(direction: direction), SpanishTranslatorAPI.quickTranslatePhrases)
        XCTAssertEqual(SpanishTranslatorAPI.speechLocaleCandidates(direction: direction), SpanishTranslatorAPI.preferredEnglishSpeechLocales)
        XCTAssertTrue(CrewTalkScreenLayout.showsAttentionButton(direction: direction))
    }

    func testConversationModeFrenchIsListenerRosterOnly() {
        // French exists as a Conversation language. Mathieu and Steve are only on the French
        // listener's roster; the English and Spanish rosters stay untouched.
        XCTAssertEqual(CrewTalkConversationLanguage.french.roster, [mathieu, steve])
        XCTAssertEqual(CrewTalkConversationLanguage.french.defaultCrew, mathieu)
        for language in [CrewTalkConversationLanguage.english, .spanish] {
            XCTAssertFalse(language.roster.contains(mathieu))
            XCTAssertFalse(language.roster.contains(steve))
            XCTAssertNotEqual(language.defaultCrew, steve)
            XCTAssertNotEqual(language.defaultCrew, mathieu)
        }
        XCTAssertEqual(CrewTalkConversationLanguage.spanish.resolvedCrew(mathieu), .titoSolano)
        XCTAssertEqual(CrewTalkConversationLanguage.english.resolvedCrew(mathieu), .bodieHale)
        XCTAssertEqual(CrewTalkConversationLanguage.spanish.resolvedCrew(steve), .titoSolano)
        XCTAssertEqual(CrewTalkConversationLanguage.english.resolvedCrew(steve), .bodieHale)
        XCTAssertEqual(CrewTalkConversationLanguage.french.resolvedCrew(steve), steve)
        XCTAssertEqual(CrewTalkConversationLanguage.french.resolvedCrew(.pearl), mathieu)
        XCTAssertEqual(CrewTalkConversationLanguage.parse("fr"), .french)
        XCTAssertEqual(CrewTalkConversationLanguage.parse("fr-CA"), .french)
        XCTAssertEqual(CrewTalkConversationLanguage.parse("fr_CA"), .french)
    }

    func testTranslateRequestBody() throws {
        let direction = SpanishTranslateDirection.englishToFrench
        let body = SpanishTranslatorAPI.requestBody(
            text: "Where's the breaker?",
            sourceLanguage: direction.sourceLanguage,
            targetLanguage: direction.targetLanguage,
            voiceMode: SpanishTranslatorAPI.translateVoiceMode(requested: .jobsite, crew: mathieu),
            crew: mathieu
        )
        XCTAssertEqual(body["sourceLanguage"] as? String, "en")
        XCTAssertEqual(body["targetLanguage"] as? String, "fr")
        XCTAssertEqual(body["crew"] as? String, "mathieuTremblay")
        XCTAssertEqual(body["voiceMode"] as? String, "clean")
        XCTAssertEqual(SpanishTranslatorAPI.translateVoiceMode(requested: .jobsite, crew: mathieu), .clean)
        let json = try SpanishTranslatorAPI.requestJSON(
            text: "Kill the power.", sourceLanguage: "en", targetLanguage: "fr", crew: mathieu
        )
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: json) as? [String: Any])
        XCTAssertEqual(object["crew"] as? String, "mathieuTremblay")
        // Steve sends his own crew key, so the server picks the vulgar prompt.
        let steveBody = SpanishTranslatorAPI.requestBody(
            text: "Where's the breaker?", sourceLanguage: "en", targetLanguage: "fr",
            voiceMode: SpanishTranslatorAPI.translateVoiceMode(requested: .jobsite, crew: steve), crew: steve
        )
        XCTAssertEqual(steveBody["crew"] as? String, "steveGagnon")
        XCTAssertEqual(steveBody["targetLanguage"] as? String, "fr")
        XCTAssertEqual(steveBody["voiceMode"] as? String, "jobsite")
        XCTAssertEqual(SpanishTranslatorAPI.translateVoiceMode(requested: .jobsite, crew: steve), .jobsite)
        XCTAssertEqual(SpanishTranslatorAPI.translateVoiceMode(requested: .clean, crew: steve), .clean)
        // Other Spanish speakers still send no crew on English → Spanish.
        XCTAssertNil(SpanishTranslatorAPI.requestBody(text: "Hi", crew: .titoSolano)["crew"])
    }

    func testSpeakRequestBodyIsFrench() {
        let body = SpanishTranslatorAPI.speakRequestBody(text: "Coupe le courant !", crew: mathieu)
        XCTAssertEqual(body["language"] as? String, "fr")
        XCTAssertEqual(body["voice"] as? String, "cCYjmrGZaI86GUJ7F2Nn")
        XCTAssertEqual(body["model"] as? String, "eleven_v3")
        XCTAssertEqual(body["text"] as? String, "Coupe le courant !")
        XCTAssertNil(body["stability"], "only Junie overrides voice settings")
        let steveBody = SpanishTranslatorAPI.speakRequestBody(text: "Coupe le courant, tabarnak !", crew: steve)
        XCTAssertEqual(steveBody["language"] as? String, "fr")
        XCTAssertEqual(steveBody["voice"] as? String, "HKFOb9iktHA85uKXydRT")
        XCTAssertEqual(steveBody["model"] as? String, "eleven_v3")
        XCTAssertNotEqual(steveBody["voice"] as? String, body["voice"] as? String)
        XCTAssertNil(steveBody["stability"])
    }

    func testSteveGagnonIdentityAndVoice() {
        XCTAssertEqual(steve.displayName, "Steve Gagnon")
        XCTAssertEqual(steve.firstName, "Steve")
        XCTAssertEqual(steve.rawValue, "steveGagnon")
        XCTAssertEqual(steve.speakLanguage, "fr")
        XCTAssertTrue(steve.speaksTranslatedLanguage)
        XCTAssertTrue(steve.isReleased)
        XCTAssertFalse(steve.prefersFemaleDeviceVoice)
        XCTAssertEqual(steve.voiceID, "HKFOb9iktHA85uKXydRT")
        XCTAssertNotEqual(steve.voiceID, mathieu.voiceID)
        XCTAssertEqual(CrewTalkMember.allCases.filter { $0.voiceID == steve.voiceID }, [steve], "his voice is his own")
        XCTAssertEqual(steve.portraitAssetName, "crewSteveGagnon")
        XCTAssertEqual(steve.talkAssetName, "crewSteveGagnonTalk")
        XCTAssertNotEqual(steve.portraitAssetName, mathieu.portraitAssetName)
        XCTAssertNotEqual(steve.appleRateFactor, mathieu.appleRateFactor)
        XCTAssertNotEqual(steve.blurb, mathieu.blurb)
        XCTAssertTrue(steve.blurb.lowercased().contains("vulgar"))
        for alias in ["Steve Gagnon", "steve", "steveGagnon", "STEVE"] {
            XCTAssertEqual(CrewTalkMember.parse(alias), steve, alias)
        }
        XCTAssertEqual(CrewTalkMember.parse("mathieu"), mathieu)
        // No local templates: raw English is never his line.
        XCTAssertEqual(CrewDialectRewrite.rewrite(crew: steve, raw: "Where's the breaker?"), "")
        XCTAssertEqual(SpanishTranslatorAPI.dockFallbackLine(crew: steve, typed: "Where's the breaker?"), "")
        XCTAssertEqual(
            SpanishTranslatorAPI.speakLanguageForLineToSpeak(crew: steve, direction: .englishToFrench, english: "Hi", spanish: "", fallback: ""),
            "fr"
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.lineToSpeak(crew: steve, direction: .englishToFrench, english: "Hi", spanish: "Crisse, salut !", fallback: "Crisse, salut !"),
            "Crisse, salut !"
        )
        XCTAssertEqual(TitoVoiceVariety.voiced(crew: steve, "Crisse, salut !"), "Crisse, salut !")
    }

    func testDraftLabelsSayFrench() {
        let draft = SpanishTranslationDraft(
            translation: "Où est le disjoncteur ?",
            dialect: "french_montreal",
            sourceText: "Where's the breaker?",
            targetLanguage: "fr"
        )
        XCTAssertEqual(draft.resultLanguageLabel, "French")
        XCTAssertEqual(draft.displayDialect, "French")
        var regional = draft
        regional.targetLanguage = "fr-CA"
        XCTAssertEqual(regional.resultLanguageLabel, "French")
        XCTAssertEqual(SpanishTranslationDraft(translation: "x", targetLanguage: "es").resultLanguageLabel, "Spanish")
        XCTAssertEqual(SpanishTranslationDraft(translation: "x", targetLanguage: "en-US").resultLanguageLabel, "English")
        let normalized = SpanishTranslatorAPI.normalizeDraft(
            ["translation": "Où est le disjoncteur ?", "targetLanguage": "fr", "dialect": "french_montreal"],
            fallbackSource: "Where's the breaker?"
        )
        XCTAssertEqual(normalized?.resultLanguageLabel, "French")
    }

    // MARK: - French → English

    func testFrenchToEnglishDirectionBasics() {
        let direction = SpanishTranslateDirection.frenchToEnglish
        XCTAssertEqual(direction.uiLabel, "French → English")
        XCTAssertEqual(direction.compactLabel, "FR → EN")
        XCTAssertEqual(direction.sourceLanguage, "fr")
        XCTAssertEqual(direction.targetLanguage, "en")
        XCTAssertEqual(direction.speakLanguage, "en")
        XCTAssertTrue(direction.listensInOtherLanguage)
        XCTAssertTrue(direction.listensInFrench)
        XCTAssertFalse(direction.listensInSpanish)
        XCTAssertTrue(SpanishTranslateDirection.spanishToEnglish.listensInOtherLanguage)
        XCTAssertFalse(SpanishTranslateDirection.spanishToEnglish.listensInFrench)
        XCTAssertFalse(SpanishTranslateDirection.englishToFrench.listensInOtherLanguage)
        for raw in ["frenchToEnglish", "fr-en", "fr→en", "french-to-english", "fr-to-en", "FR_TO_EN"] {
            XCTAssertEqual(SpanishTranslateDirection.parse(raw), direction, raw)
        }
        XCTAssertEqual(SpanishTranslateDirection(rawValue: "frenchToEnglish"), direction)
        XCTAssertEqual(SpanishTranslatorAPI.speakLanguageForDirection(direction), "en")
        XCTAssertEqual(SpanishTranslatorAPI.quickPhrases(direction: direction), SpanishTranslatorAPI.quickFrenchTranslatePhrases)
        XCTAssertEqual(SpanishTranslatorAPI.quickFrenchTranslatePhrases.count, SpanishTranslatorAPI.quickTranslatePhrases.count)
        XCTAssertTrue(SpanishTranslatorAPI.quickFrenchTranslatePhrases.contains("Où est le breaker?"))
        XCTAssertTrue(SpanishTranslatorAPI.quickFrenchTranslatePhrases.contains("C'est vivant, touche pas à ça pantoute."))
        XCTAssertFalse(CrewTalkScreenLayout.showsAttentionButton(direction: direction))
        XCTAssertTrue(SpanishTranslatorAPI.reverseAttentionHelp.contains("French"))
        XCTAssertEqual(SpanishTranslatorAPI.statusListeningFrench, "Listening · French")
        XCTAssertEqual(SpanishTranslatorAPI.typedPlaceholder(direction: direction), "Or type French here")
        XCTAssertEqual(SpanishTranslatorAPI.emptySourceMessage(direction: direction), "Say or type something in French first.")
        XCTAssertTrue(SpanishTranslatorAPI.speechUnavailableMessage(direction: direction).contains("French"))
        XCTAssertFalse(SpanishTranslatorAPI.speechUnavailableMessage(direction: direction).contains("Spanish"))
        XCTAssertTrue(SpanishTranslatorAPI.playbackHelp(direction: direction).contains("English"))
        XCTAssertTrue(SpanishTranslatorAPI.statusHelp(direction: direction).contains("French"))
        XCTAssertTrue(SpanishTranslatorAPI.quickLinesHelp(direction: direction).contains("French"))
        // Existing labels unchanged.
        XCTAssertEqual(SpanishTranslateDirection.englishToFrench.uiLabel, "English → French")
        XCTAssertEqual(SpanishTranslateDirection.spanishToEnglish.compactLabel, "ES → EN")
        XCTAssertEqual(SpanishTranslateDirection.allCases.count, 5)
    }

    func testFrenchToEnglishUsesCanadianFrenchDictation() {
        let direction = SpanishTranslateDirection.frenchToEnglish
        XCTAssertEqual(SpanishTranslatorAPI.speechLocaleCandidates(direction: direction), ["fr-CA", "fr", "fr-FR"])
        XCTAssertEqual(SpanishTranslatorAPI.bestSpeechLocale(direction: direction, available: ["en-US", "fr-FR", "fr-CA"]), "fr-CA")
        XCTAssertEqual(SpanishTranslatorAPI.bestSpeechLocale(direction: direction, available: ["en_US", "fr_FR", "fr_CA"]), "fr_CA")
        XCTAssertEqual(SpanishTranslatorAPI.bestSpeechLocale(direction: direction, available: ["en-US", "fr-FR"]), "fr-FR")
        XCTAssertNil(SpanishTranslatorAPI.bestSpeechLocale(direction: direction, available: ["en-US", "es-US"]))
        // Spanish and English directions never pick French.
        XCTAssertEqual(SpanishTranslatorAPI.bestSpeechLocale(direction: .spanishToEnglish, available: ["fr-CA", "es-US"]), "es-US")
        XCTAssertEqual(SpanishTranslatorAPI.bestSpeechLocale(direction: .englishToSpanish, available: ["fr-CA", "en-US"]), "en-US")
    }

    func testFrenchToEnglishRosterRequestAndApple() throws {
        let direction = SpanishTranslateDirection.frenchToEnglish
        XCTAssertEqual(CrewTalkMember.roster(for: direction), CrewTalkMember.roster(for: .spanishToEnglish))
        XCTAssertEqual(CrewTalkMember.defaultMember(for: direction), .bodieHale)
        XCTAssertFalse(CrewTalkMember.roster(for: direction).contains(mathieu))
        let body = SpanishTranslatorAPI.requestBody(
            text: "Où est le breaker?",
            sourceLanguage: direction.sourceLanguage,
            targetLanguage: direction.targetLanguage,
            voiceMode: .jobsite,
            crew: .bodieHale
        )
        XCTAssertEqual(body["sourceLanguage"] as? String, "fr")
        XCTAssertEqual(body["targetLanguage"] as? String, "en")
        XCTAssertEqual(body["crew"] as? String, "bodieHale")
        let candidates = SpanishTranslatorAPI.appleTranslationCandidates(direction: direction)
        XCTAssertEqual(candidates.sources, SpanishTranslatorAPI.preferredAppleFrenchLanguageIDs)
        XCTAssertEqual(candidates.sources.first, "fr-CA")
        XCTAssertEqual(candidates.targets, SpanishTranslatorAPI.preferredAppleEnglishLanguageIDs)
    }

    func testFrenchToEnglishSpeaksEnglishNeverFrench() {
        let french = "C'est vivant, touche pas à ça pantoute."
        let english = "That's live. Don't touch it."
        let persona = "Hey, that's live — hands off."
        let draft = SpanishTranslationDraft(
            translation: english, sourceText: french, sourceLanguage: "fr", targetLanguage: "en",
            personaLine: persona, personaCrew: "bodieHale"
        )
        XCTAssertEqual(draft.resultLanguageLabel, "English")
        XCTAssertEqual(SpanishTranslatorAPI.englishResultLine(draft: draft, crew: .bodieHale), persona)
        for crew in CrewTalkMember.roster(for: .frenchToEnglish) where !crew.speaksTranslatedLanguage {
            let spoken = SpanishTranslatorAPI.lineToSpeak(crew: crew, direction: .frenchToEnglish, english: english, spanish: french, fallback: french)
            XCTAssertFalse(spoken.contains("pantoute"), "\(crew) spoke the French")
            XCTAssertFalse(spoken.isEmpty)
            let dock = SpanishTranslatorAPI.spokenAnswerForDock(crew: crew, direction: .frenchToEnglish, english: english, spanish: french, fallback: french)
            XCTAssertFalse(dock.contains("pantoute"), "\(crew) docked the French")
            XCTAssertEqual(SpanishTranslatorAPI.dialectHelperLine(crew: crew, direction: .frenchToEnglish, english: english, spanish: french, fallback: french), "")
        }
        XCTAssertEqual(
            SpanishTranslatorAPI.lineToSpeak(crew: .bodieHale, direction: .frenchToEnglish, english: english, spanish: french, fallback: french),
            SpanishTranslatorAPI.lineToSpeak(crew: .bodieHale, direction: .spanishToEnglish, english: english, spanish: french, fallback: french)
        )
    }

    func testStateMachineSwitchesToAndFromFrenchToEnglish() {
        func step(_ state: CrewTalkState, _ event: CrewTalkEvent) -> CrewTalkState {
            CrewTalkStateMachine.reduce(state, event).state
        }
        var state = step(CrewTalkState(), .setDirection(.frenchToEnglish))
        XCTAssertEqual(state.direction, .frenchToEnglish)
        XCTAssertEqual(state.crew, .bodieHale)
        state = step(state, .setCrew(.juniePell))
        XCTAssertEqual(state.crew, .juniePell)
        // Spanish → English shares the roster, so the English helper stays.
        state = step(state, .setDirection(.spanishToEnglish))
        XCTAssertEqual(state.crew, .juniePell)
        state = step(state, .setDirection(.frenchToEnglish))
        XCTAssertEqual(state.crew, .juniePell)
        // Off-roster picks land on Bodie; French-speaking Mathieu is not on this roster.
        state = step(state, .setCrew(mathieu))
        XCTAssertEqual(state.crew, .bodieHale)
        // Back to a Spanish/French-speaking direction swaps in that direction's default.
        state = step(state, .setDirection(.englishToFrench))
        XCTAssertEqual(state.crew, mathieu)
        state = step(state, .setDirection(.frenchToEnglish))
        XCTAssertEqual(state.crew, .bodieHale)
    }

    func testOnDeviceFallbackIsFrenchNeverSpanish() {
        let candidates = SpanishTranslatorAPI.appleTranslationCandidates(direction: .englishToFrench)
        XCTAssertEqual(candidates.sources, ["en"])
        XCTAssertEqual(candidates.targets.first, "fr-CA")
        XCTAssertTrue(candidates.targets.allSatisfy { $0.hasPrefix("fr") })
        XCTAssertTrue(SpanishTranslatorAPI.appleTranslationCandidates(direction: .englishToSpanish).targets.allSatisfy { $0.hasPrefix("es") })
        let draft = SpanishTranslatorAPI.appleOnDeviceDraft(
            translation: "Où est le disjoncteur ?", sourceText: "Where's the breaker?", targetLanguageID: "fr-CA", sourceLanguageID: "en"
        )
        XCTAssertEqual(draft.resultLanguageLabel, "French")
        XCTAssertEqual(draft.engine, "apple")
        XCTAssertEqual(draft.dialect, "apple_on_device_fr")
        XCTAssertEqual(draft.displayDialect, "On-device French (Apple)")
        XCTAssertFalse(draft.notes.contains("Spanish"))
    }

    func testAppleVoiceLocaleAndFrenchVoiceRanking() {
        XCTAssertEqual(SpanishTranslatorAPI.appleVoiceLocale(speakLanguage: "fr"), "fr-CA")
        XCTAssertEqual(SpanishTranslatorAPI.appleVoiceLocale(speakLanguage: "es"), "es-US")
        XCTAssertEqual(SpanishTranslatorAPI.appleVoiceLocale(speakLanguage: "en"), "en-US")
        XCTAssertEqual(SpanishTranslatorAPI.bestFrenchVoiceLanguage(from: ["fr-FR", "en-US", "fr_CA", "es-MX"]), "fr_CA")
        XCTAssertNil(SpanishTranslatorAPI.bestFrenchVoiceLanguage(from: ["en-US", "es-MX"]))
        XCTAssertEqual(SpanishTranslatorAPI.frenchVoiceScore(language: "es-MX"), -1)
    }

    /// A French speaker is never handed English: not to show, not to speak, not as a fallback.
    func testFrenchSpeakerNeverSpeaksEnglish() {
        let direction = SpanishTranslateDirection.englishToFrench
        let english = "Where's the breaker?"
        // Typed English, translation not back yet.
        XCTAssertEqual(SpanishTranslatorAPI.dockFallbackLine(crew: mathieu, typed: english), "")
        XCTAssertEqual(CrewDialectRewrite.rewrite(crew: mathieu, raw: english), "")
        XCTAssertEqual(
            SpanishTranslatorAPI.lineToSpeak(crew: mathieu, direction: direction, english: english, spanish: "", fallback: ""),
            ""
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.spokenAnswerForDock(crew: mathieu, direction: direction, english: english, spanish: "", fallback: ""),
            ""
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.dialectHelperLine(crew: mathieu, direction: direction, english: english, spanish: "", fallback: ""),
            ""
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.speakLanguageForLineToSpeak(crew: mathieu, direction: direction, english: english, spanish: "", fallback: ""),
            "fr"
        )
        // Translation arrives: the French line is shown and spoken, in French.
        let french = "Où est le disjoncteur ?"
        XCTAssertEqual(
            SpanishTranslatorAPI.lineToSpeak(crew: mathieu, direction: direction, english: english, spanish: french, fallback: french),
            french
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.spokenAnswerForDock(crew: mathieu, direction: direction, english: english, spanish: french, fallback: french),
            french
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.speakLanguageForLineToSpeak(crew: mathieu, direction: direction, english: english, spanish: french, fallback: french),
            "fr"
        )
        XCTAssertEqual(
            SpanishTranslatorAPI.finishSpeakAfterDraft(crew: mathieu, direction: direction, english: english, spanish: french, draftTranslation: french),
            .speak(french)
        )
        // Draft translation alone (nothing in the slots) still speaks French, never the English source.
        XCTAssertEqual(
            SpanishTranslatorAPI.finishSpeakAfterDraft(crew: mathieu, direction: direction, english: english, spanish: "", draftTranslation: french),
            .speak(french)
        )
        // English speakers keep their behavior.
        XCTAssertEqual(SpanishTranslatorAPI.dockFallbackLine(crew: .bodieHale, typed: english), english)
    }

    func testStateMachineKeepsFrenchCrewOnTheirRoster() {
        func step(_ state: CrewTalkState, _ event: CrewTalkEvent) -> CrewTalkState {
            CrewTalkStateMachine.reduce(state, event).state
        }
        var state = step(CrewTalkState(), .setDirection(.englishToFrench))
        XCTAssertEqual(state.direction, .englishToFrench)
        XCTAssertEqual(state.crew, mathieu)
        // Steve is on the English → French roster; nobody else is.
        state = step(state, .setCrew(steve))
        XCTAssertEqual(state.crew, steve)
        // An off-roster pick lands on the direction default (Mathieu), never on a Spanish speaker.
        state = step(state, .setCrew(.titoSolano))
        XCTAssertEqual(state.crew, mathieu)
        state = step(state, .setCrew(steve))
        state = step(state, .setCrew(mathieu))
        XCTAssertEqual(state.crew, mathieu)
        state = step(state, .setCrew(steve))
        XCTAssertEqual(state.crew, steve)
        state = step(state, .setCrew(mathieu))
        // Switching direction away from French resets Steve to the new default too.
        var steveState = step(step(CrewTalkState(), .setDirection(.englishToFrench)), .setCrew(steve))
        steveState = step(steveState, .setDirection(.spanishToEnglish))
        XCTAssertEqual(steveState.crew, .bodieHale)
        // Leaving French drops him back to the Spanish default.
        state = step(state, .setDirection(.englishToSpanish))
        XCTAssertEqual(state.crew, .titoSolano)
        state = step(state, .setCrew(mathieu))
        XCTAssertEqual(state.crew, .titoSolano)
        state = step(state, .setCrew(steve))
        XCTAssertEqual(state.crew, .titoSolano)
        state = step(state, .setDirection(.spanishToEnglish))
        XCTAssertEqual(state.crew, .bodieHale)
    }

    func testHelpStringsNameFrench() {
        let direction = SpanishTranslateDirection.englishToFrench
        XCTAssertTrue(SpanishTranslatorAPI.statusHelp(direction: direction).contains("French"))
        XCTAssertFalse(SpanishTranslatorAPI.statusHelp(direction: direction).contains("Spanish"))
        XCTAssertTrue(SpanishTranslatorAPI.playbackHelp(direction: direction).contains("French"))
        XCTAssertTrue(SpanishTranslatorAPI.quickLinesHelp(direction: direction).contains("French"))
        XCTAssertEqual(SpanishTranslatorAPI.typedPlaceholder(direction: direction), "Or type English here")
        XCTAssertEqual(SpanishTranslatorAPI.emptySourceMessage(direction: direction), "Say or type something in English first.")
    }
}
