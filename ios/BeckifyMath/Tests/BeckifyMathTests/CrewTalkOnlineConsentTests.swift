import XCTest
@testable import BeckifyMath

/// Crew Talk must ask before words or voice go to an outside AI service, and nothing may be
/// sent until the answer is yes. The app target is not linked here, so the upload client, the
/// permission texts and the privacy policy are read as committed files.
final class CrewTalkOnlineConsentTests: XCTestCase {
    private var ios: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    private func file(_ relative: String) throws -> String {
        try String(contentsOf: ios.appendingPathComponent(relative), encoding: .utf8)
    }

    func testNothingIsSentUntilTheAnswerIsYes() {
        XCTAssertEqual(CrewTalkOnlineConsent.parse(nil), .notAsked)
        XCTAssertEqual(CrewTalkOnlineConsent.parse(""), .notAsked)
        XCTAssertEqual(CrewTalkOnlineConsent.parse("something new"), .notAsked)
        XCTAssertFalse(CrewTalkOnlineConsent.notAsked.allowsUpload)
        XCTAssertFalse(CrewTalkOnlineConsent.declined.allowsUpload)
        XCTAssertTrue(CrewTalkOnlineConsent.allowed.allowsUpload)
        XCTAssertTrue(CrewTalkOnlineConsent.notAsked.needsQuestion)
        XCTAssertFalse(CrewTalkOnlineConsent.declined.needsQuestion)
        for answer in CrewTalkOnlineConsent.allCases {
            XCTAssertEqual(CrewTalkOnlineConsent.parse(answer.rawValue), answer)
        }
    }

    func testTheQuestionSaysWhoGetsTheWords() {
        for text in [CrewTalkOnlineConsent.question, SpanishTranslatorAPI.disclaimer] {
            XCTAssertTrue(text.contains("api.beckify.com"), text)
            XCTAssertTrue(text.contains("OpenAI"), text)
            XCTAssertTrue(text.contains("ElevenLabs"), text)
        }
        XCTAssertTrue(CrewTalkOnlineConsent.question.contains("recording"))
        XCTAssertTrue(CrewTalkOnlineConsent.question.contains("Apple"))
        XCTAssertTrue(SpanishTranslatorAPI.autoDisclaimer.contains("OpenAI"))
    }

    func testEveryCrewTalkUploadChecksTheAnswerFirst() throws {
        let client = try file("Beckify/Sensors/BeckifyVisionClient.swift")
        let start = try XCTUnwrap(client.range(of: "enum BeckifyAIClient"))
        let end = try XCTUnwrap(client.range(of: "enum BeckifyVisionClient"))
        let body = client[start.upperBound..<end.lowerBound]
        let requests = body.components(separatedBy: "URLSession.shared.").count - 1
        let checks = body.components(separatedBy: "try requireCrewTalkPermission()").count - 1
        XCTAssertGreaterThan(requests, 0)
        XCTAssertEqual(checks, requests, "each request needs its own check")
    }

    func testServiceErrorsReadLikePlainEnglish() {
        let messages = [0, 404, 405, 413, 415, 422, 429, 500, 503].flatMap { status in
            ["https://api.beckify.com/api/translate", "https://user.github.io/api/translate"].flatMap { endpoint in
                [
                    SpanishTranslatorAPI.formatTranslateError(status: status, message: nil, endpoint: endpoint),
                    SpanishTranslatorAPI.formatSpeakError(status: status, message: nil, endpoint: endpoint),
                    SpanishTranslatorAPI.formatTranscribeError(status: status, message: nil, endpoint: endpoint),
                ]
            }
        } + [SpanishTranslatorAPI.onDeviceUnavailableMessage(apiError: nil)]
        // The server names its missing setting; a person should not see that.
        for text in [
            SpanishTranslatorAPI.formatTranslateError(status: 503, message: "OPENAI_API_KEY is not set", endpoint: ""),
            SpanishTranslatorAPI.formatSpeakError(status: 503, message: "OPENAI_API_KEY is not set", endpoint: ""),
            SpanishTranslatorAPI.formatTranscribeError(status: 503, message: "OPENAI_API_KEY is not set", endpoint: ""),
        ] {
            XCTAssertFalse(text.contains("KEY"), text)
        }
        for message in messages {
            for word in ["deploy", "Vercel", "POST", "provider key", "API", "TTS", "HTTP", "GitHub"] {
                XCTAssertFalse(message.contains(word), "“\(word)” in: \(message)")
            }
        }
    }

    // MARK: What iOS shows when it asks for permission

    private func permissionTexts(_ key: String) throws -> [String] {
        try file("Beckify.xcodeproj/project.pbxproj")
            .components(separatedBy: "\n")
            .filter { $0.contains("INFOPLIST_KEY_\(key) = ") && !$0.contains("Beckify Drive connects") }
            .map { $0.components(separatedBy: " = ").dropFirst().joined(separator: " = ") }
    }

    func testPermissionTextsAreShortPlainAndComplete() throws {
        let mustName: [String: [String]] = [
            "NSBluetoothAlwaysUsageDescription": ["OBD-II", "BLE Scanner", "Stillness"],
            "NSBluetoothPeripheralUsageDescription": ["OBD-II", "BLE Scanner", "Stillness"],
            "NSLocationWhenInUseUsageDescription": ["Drive", "Wi-Fi", "Solar", "Open-Meteo", "National Weather Service", "Apple Maps"],
            "NSLocalNetworkUsageDescription": ["Wi-Fi Path", "Cellular Path"],
            "NSCameraUsageDescription": ["nameplate", "panel", "Analyze"],
            "NSMicrophoneUsageDescription": ["Crew Talk", "CarPlay", "Noise Meter", "Auto-detect", "api.beckify.com", "OpenAI"],
            "NSSpeechRecognitionUsageDescription": ["Crew Talk", "CarPlay"],
            "NSMotionUsageDescription": ["Barometer", "Drive", "Level"],
        ]
        for (key, names) in mustName {
            let texts = try permissionTexts(key)
            XCTAssertGreaterThanOrEqual(texts.count, 2, "\(key): Debug and Release")
            XCTAssertEqual(Set(texts).count, 1, "\(key): Debug and Release must match")
            let text = try XCTUnwrap(texts.first)
            for name in names {
                XCTAssertTrue(text.contains(name), "\(key) does not mention \(name)")
            }
            XCTAssertLessThanOrEqual(text.count, 380, "\(key) is \(text.count) characters")
            for word in ["signalStrength", "RSSI", "TCP", "SSID", "API", "RF "] {
                XCTAssertFalse(text.contains(word), "\(key) says “\(word)”")
            }
        }
    }

    func testThePrivacyPolicyIsAboutTheReleasedApp() throws {
        let policy = try file("docs/PRIVACY.md")
        for phrase in ["this branch", "drive-merge-108", "This checkout"] {
            XCTAssertFalse(policy.contains(phrase), phrase)
        }
        for name in ["OpenAI", "ElevenLabs", "asks before", "Home, Work", "Say an address"] {
            XCTAssertTrue(policy.contains(name), name)
        }
    }
}
