import XCTest
@testable import BeckifyMath

/// #493: source-level lock on the in-app RF / sensor honesty copy, so a future edit cannot show a
/// fabricated Wi-Fi / cellular power number, drop the honesty banner above the gauges, call TCP RTT
/// "ping", or remove the uncalibrated / not-a-sound-camera disclaimers. Reads the committed SwiftUI
/// sources (the app target is not linked into BeckifyMath). Not a screenshot or device check.
final class SensorHonestyLockTests: XCTestCase {
    /// Committed source with `//` and `/* */` comments removed, so commented-out UI cannot satisfy a check.
    private func source(_ relative: String) throws -> String {
        let ios = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // BeckifyMathTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // BeckifyMath
            .deletingLastPathComponent() // ios
        return Self.strippingComments(try String(contentsOf: ios.appendingPathComponent(relative), encoding: .utf8))
    }

    /// Removes Swift comments while leaving string literals (e.g. "https://…") intact.
    static func strippingComments(_ text: String) -> String {
        let chars = Array(text)
        var out = ""
        var i = 0
        var inString = false
        while i < chars.count {
            let c = chars[i]
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            if inString {
                out.append(c)
                if c == "\\", let next { out.append(next); i += 2; continue }
                if c == "\"" { inString = false }
                i += 1
            } else if c == "/", next == "/" {
                while i < chars.count, chars[i] != "\n" { i += 1 }
            } else if c == "/", next == "*" {
                // Swift block comments nest: track depth so `/* /* x */ banner */` is fully removed.
                var depth = 1
                i += 2
                while i < chars.count, depth > 0 {
                    if chars[i] == "/", i + 1 < chars.count, chars[i + 1] == "*" { depth += 1; i += 2; continue }
                    if chars[i] == "*", i + 1 < chars.count, chars[i + 1] == "/" { depth -= 1; i += 2; continue }
                    i += 1
                }
            } else {
                if c == "\"" { inString = true }
                out.append(c)
                i += 1
            }
        }
        return out
    }

    private func matches(_ pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            XCTFail("bad pattern \(pattern)")
            return []
        }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    /// The brace-matched `var body: some View { … }` of `viewStruct` (comments already stripped).
    static func viewBody(_ viewStruct: String, in text: String) -> Substring? {
        guard let view = text.range(of: "struct \(viewStruct): View"),
              let decl = text.range(of: "var body: some View", range: view.upperBound..<text.endIndex),
              let open = text[decl.upperBound...].firstIndex(of: "{") else { return nil }
        var depth = 0
        var i = open
        while i < text.endIndex {
            if text[i] == "{" { depth += 1 }
            if text[i] == "}" {
                depth -= 1
                if depth == 0 { return text[open...i] }
            }
            i = text.index(after: i)
        }
        return nil
    }

    /// Every string-interpolated expression (balanced parentheses) that is followed by a power unit,
    /// e.g. `"\(rssi) dBm"` or `"\(Format.number(rssi, digits: 0)) dBm"`.
    static func interpolatedPowerUnits(in text: String) -> [String] {
        let chars = Array(text)
        var hits: [String] = []
        var i = 0
        while i + 1 < chars.count {
            guard chars[i] == "\\", chars[i + 1] == "(" else { i += 1; continue }
            var depth = 0
            var j = i + 1
            while j < chars.count {
                if chars[j] == "(" { depth += 1 }
                if chars[j] == ")" { depth -= 1; if depth == 0 { break } }
                j += 1
            }
            guard j < chars.count else { break }
            var k = j + 1
            while k < chars.count, chars[k] == " " || chars[k] == "\u{00A0}" { k += 1 }
            let tail = String(chars[k..<min(chars.count, k + 4)])
            if tail.hasPrefix("dBm") || tail.hasPrefix("dB ") || tail.hasPrefix("dB\"") {
                hits.append(String(chars[i...min(chars.count - 1, k + 2)]))
            }
            i = j + 1
        }
        return hits
    }

    /// Single-line and triple-quoted (multiline) string literals.
    static func stringLiterals(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #""""[\s\S]*?"""|"(?:[^"\\\n]|\\.)*""#) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    /// String literals that hard-code or interpolate a power reading, e.g. `"-67 dBm"`, `"RSRP −98"`
    /// or `"RSRP \(value)"`. Metric names match case-insensitively; "not RSRP" with no value passes.
    static func literalPowerReadings(in text: String) -> [String] {
        let pattern = #"[-−–]?\d+(?:\.\d+)?\s*dBm?\b|(?i:RSSI|RSRP|RSRQ|SINR)\s*[:=]?\s*(?:[-−–]?\d|\\\()"#
        return stringLiterals(in: text).filter { $0.range(of: pattern, options: .regularExpression) != nil }
    }

    /// Every "ping" left after removing the allowed negated phrases; any remainder calls RTT a ping.
    static func unnegatedPings(in literal: String) -> Int {
        var rest = literal
        for allowed in ["not ICMP ping", "cannot send ICMP ping", "cannot ICMP ping", "ICMP ping is not available"] {
            rest = rest.replacingOccurrences(of: allowed, with: "", options: .caseInsensitive)
        }
        guard let regex = try? NSRegularExpression(pattern: #"\bping"#, options: .caseInsensitive) else { return 0 }
        return regex.numberOfMatches(in: rest, range: NSRange(rest.startIndex..., in: rest))
    }

    /// Ways the displayed RTT copy fails to say TCP. Only string literals count, so identifiers such as
    /// `TCPConnectProbe` cannot satisfy the lock.
    private func rttCopyProblems(in text: String) -> [String] {
        func namesTCP(_ copy: String) -> Bool { copy.range(of: #"\bTCP\b"#, options: .regularExpression) != nil }
        var problems: [String] = []
        let describesTCP = Self.stringLiterals(in: text).contains {
            ($0.contains("RTT") || $0.contains("connect time")) && namesTCP($0)
        }
        if !describesTCP { problems.append("no literal describes the RTT / connect time as TCP") }
        let required = [
            ("rttMessage default", #"var rttMessage\s*=\s*"(?:[^"\\\n]|\\.)*""#),
            ("RTT probe accessibilityHint", #"\.accessibilityHint\("Times (?:[^"\\\n]|\\.)*""#),
        ]
        for (name, pattern) in required {
            let found = matches(pattern, in: text)
            if found.isEmpty { problems.append("\(name) not found") }
            problems += found.filter { !namesTCP($0) }.map { "\(name) does not say TCP: \($0)" }
        }
        return problems
    }

    private let rfViews = ["Beckify/Sensors/WiFiStatusView.swift", "Beckify/Sensors/CellularStatusView.swift"]

    func testWiFiPathShowsTheHonestyBannerAboveTheStrengthGauge() throws {
        let wifi = try source("Beckify/Sensors/WiFiStatusView.swift")
        let body = try XCTUnwrap(Self.viewBody("WiFiStatusView", in: wifi), "WiFiStatusView body not found")
        let banner = try XCTUnwrap(body.range(of: "RFHonestyBanner(")?.lowerBound, "Wi-Fi honesty banner removed from the body")
        let gauge = try XCTUnwrap(body.range(of: "WiFiStrengthGauge(")?.lowerBound, "Wi-Fi gauge missing from the body")
        XCTAssertLessThan(banner, gauge, "Wi-Fi honesty banner must sit above the gauge")
        XCTAssertTrue(wifi.contains(#"title: "No Wi‑Fi dBm on iOS""#))
        XCTAssertTrue(wifi.contains("App Store apps cannot read RSSI or dBm."))
        XCTAssertTrue(wifi.contains("Percent and four bars use Apple’s 0…1 signalStrength. Not dBm."))
    }

    func testCellularPathShowsTheHonestyBannerAboveTheGauges() throws {
        let cell = try source("Beckify/Sensors/CellularStatusView.swift")
        let body = try XCTUnwrap(Self.viewBody("CellularStatusView", in: cell), "CellularStatusView body not found")
        let banner = try XCTUnwrap(body.range(of: "RFHonestyBanner(")?.lowerBound, "Cellular honesty banner removed from the body")
        let gauges = try XCTUnwrap(body.range(of: "CellularNetworkGauges(")?.lowerBound, "Cellular gauges missing from the body")
        XCTAssertLessThan(banner, gauges, "Cellular honesty banner must sit above the gauges")
        XCTAssertTrue(cell.contains(#"title: "No cellular dBm on iOS""#))
        XCTAssertTrue(cell.contains("iOS does not let apps read signal strength (RSRP, RSRQ, SINR, RSSI, or dBm) or bars."))
        XCTAssertTrue(cell.contains("Generation is the reported radio access technology, not RSRP. The other gauge is TCP connect time in milliseconds, not dBm."))
        XCTAssertTrue(cell.contains("It does not share RSRP, RSRQ, SINR, RSSI, or dBm."))
    }

    func testRFViewsNeverDisplayAPowerNumber() throws {
        for path in rfViews {
            let text = try source(path)
            // No result row labelled as a power / quality reading.
            let rows = matches(#"ResultRow\(\s*label:\s*"[^"]*(dBm|RSSI|RSRP|RSRQ|SINR|Signal strength)[^"]*""#, in: text)
            XCTAssertTrue(rows.isEmpty, "\(path) shows an RF power row: \(rows)")
            // No interpolated value rendered with a power unit, e.g. "\(Format.number(rssi, digits: 0)) dBm".
            let interpolated = Self.interpolatedPowerUnits(in: text)
            XCTAssertTrue(interpolated.isEmpty, "\(path) formats a number as dBm: \(interpolated)")
            // No hard-coded power reading in any string literal (ResultRow value, Text, etc.).
            let hardCoded = Self.literalPowerReadings(in: text)
            XCTAssertTrue(hardCoded.isEmpty, "\(path) hard-codes an RF power reading: \(hardCoded)")
            // No private status-bar scraping or RSSI keys.
            for forbidden in ["UIStatusBar", "statusBarWindow", "signalStrengthBars", "kCTRegistration", "_RSSI"] {
                XCTAssertFalse(text.contains(forbidden), "\(path) references \(forbidden)")
            }
        }
    }

    func testSharedRFBannerRendersTitleAndDetail() throws {
        let support = try source("Beckify/Sensors/SensorSupport.swift")
        let banner = try XCTUnwrap(Self.viewBody("RFHonestyBanner", in: support), "RFHonestyBanner body not found")
        XCTAssertTrue(banner.contains("Text(title)"), "RFHonestyBanner stopped rendering its title")
        XCTAssertTrue(banner.contains("Text(detail)"), "RFHonestyBanner stopped rendering its detail")
    }

    func testEmptyCarrierFieldsStayBlank() {
        // CTCarrier is deprecated; empty / "--" subscriber fields render as a dash, never a placeholder carrier.
        XCTAssertEqual(CellularRadioIdentity.displayField(""), "—")
        XCTAssertEqual(CellularRadioIdentity.displayField("   "), "—")
        XCTAssertEqual(CellularRadioIdentity.displayField("--"), "—")
        XCTAssertEqual(CellularRadioIdentity.displayField(nil), "—")
        XCTAssertNil(CellularRadioIdentity.plmn(mcc: "", mnc: ""))
        XCTAssertNil(CellularRadioIdentity.displayISO("--"))
    }

    func testRTTIsTCPRTTNeverPing() throws {
        for path in rfViews {
            let text = try source(path)
            let problems = rttCopyProblems(in: text)
            XCTAssertTrue(problems.isEmpty, "\(path) must name the probe TCP: \(problems)")
            XCTAssertFalse(
                matches(#"ResultCard\(title: "Link quality \(RTT\)"\)"#, in: text).isEmpty,
                "\(path) must title the RTT card \"Link quality (RTT)\""
            )
            // Every “ping” in a string literal must be negated; each occurrence is checked.
            let literals = Self.stringLiterals(in: text)
            for literal in literals {
                XCTAssertEqual(Self.unnegatedPings(in: literal), 0, "\(path) calls RTT a ping: \(literal.prefix(120))")
            }
        }
    }

    /// The lock helpers reject the regressions they exist for (synthetic mutations, not app source).
    func testLockHelpersCatchMutations() {
        // Commented-out banner does not count, but URLs inside strings survive.
        let commented = """
        struct FakeView: View {
            var body: some View {
                // RFHonestyBanner(title: "x")
                /* RFHonestyBanner(title: "y") */
                Text("https://beckify.com")
                WiFiStrengthGauge(strength: nil, onWiFi: true)
            }
            private var other: some View { RFHonestyBanner(title: "z") }
        }
        """
        let stripped = Self.strippingComments(commented)
        let body = Self.viewBody("FakeView", in: stripped)
        XCTAssertNotNil(body)
        XCTAssertNil(body?.range(of: "RFHonestyBanner("), "commented or out-of-body banner must not count")
        XCTAssertTrue(stripped.contains("https://beckify.com"))

        // Nested block comments are fully removed, as Swift does.
        let nested = Self.strippingComments("a /* /* disabled */ RFHonestyBanner(title: \"x\") */ b")
        XCTAssertFalse(nested.contains("RFHonestyBanner"), nested)

        // Multiline literals are checked too.
        let multiline = "let hint = \"\"\"\nMeasures ICMP ping.\n\"\"\"\n"
        let found = Self.stringLiterals(in: multiline)
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found.map(Self.unnegatedPings).reduce(0, +), 1)

        // Nested-parenthesis interpolation followed by dBm is caught.
        XCTAssertEqual(Self.interpolatedPowerUnits(in: #"Text("\(Format.number(rssi, digits: 0)) dBm")"#).count, 1)
        XCTAssertEqual(Self.interpolatedPowerUnits(in: #"Text("\(rssi) dBm")"#).count, 1)
        XCTAssertEqual(Self.interpolatedPowerUnits(in: #"Text("\(ms) ms, not dBm")"#).count, 0)

        // Hard-coded power readings in any literal are caught; honest "not dBm" copy is not.
        XCTAssertEqual(Self.literalPowerReadings(in: #"ResultRow(label: "Strength", value: "-67 dBm")"#).count, 1)
        XCTAssertEqual(Self.literalPowerReadings(in: #"Text("RSRP −98")"#).count, 1)
        XCTAssertEqual(Self.literalPowerReadings(in: #"Text("Signal 3.5dB")"#).count, 1)
        XCTAssertTrue(Self.literalPowerReadings(in: #"Text("Percent and four bars. Not dBm.")"#).isEmpty)

        // A metric name followed by an interpolated value is caught; honest negated copy is not.
        XCTAssertEqual(Self.literalPowerReadings(in: #"Text("RSRP \(Int(model.signalStrength ?? 0) - 98)")"#).count, 1)
        XCTAssertEqual(Self.literalPowerReadings(in: #"Text("rssi: \(value)")"#).count, 1)
        XCTAssertEqual(Self.literalPowerReadings(in: #"Text("Sinr=\(value)")"#).count, 1)
        XCTAssertTrue(Self.literalPowerReadings(in: #"Text("Gauge is radio type, not RSRP.")"#).isEmpty)
        XCTAssertTrue(Self.literalPowerReadings(in: #"Text("Apps cannot read RSRP, RSRQ, SINR, RSSI, or dBm.")"#).isEmpty)

        // TCP in identifiers does not satisfy the RTT lock once the displayed copy says UDP.
        let honestRTT = """
        let probe = TCPConnectProbe()
        let gate = TCPProbeCompletionGate()
        var rttMessage = "TCP connect time to a host."
        Button("Measure RTT") {}.accessibilityHint("Times a TCP connect to the chosen host.")
        """
        XCTAssertEqual(rttCopyProblems(in: honestRTT), [])
        let udpRTT = """
        let probe = TCPConnectProbe()
        let gate = TCPProbeCompletionGate()
        var rttMessage = "UDP connect time to a host."
        Button("Measure RTT") {}.accessibilityHint("Times a UDP connect to the chosen host.")
        """
        XCTAssertTrue(udpRTT.contains("TCP"))
        XCTAssertEqual(rttCopyProblems(in: udpRTT).count, 3)

        // Every ping occurrence is checked, not just the first negated one.
        XCTAssertEqual(Self.unnegatedPings(in: "Measures ICMP ping. Not ICMP ping."), 1)
        XCTAssertEqual(Self.unnegatedPings(in: "Not ICMP ping and not RSRP."), 0)
        XCTAssertEqual(Self.unnegatedPings(in: "App Store apps cannot send ICMP ping."), 0)
        XCTAssertEqual(Self.unnegatedPings(in: "Ping the gateway"), 1)
    }

    func testNoiseMeterAndAcousticImagerKeepTheirDisclaimers() throws {
        let noise = try source("Beckify/Sensors/NoiseMeterView.swift")
        XCTAssertTrue(noise.contains("relative dBFS in the audible band, not calibrated dB SPL"))
        XCTAssertTrue(noise.contains("Not dB SPL, not A-weighted, not OSHA, not a calibrated SLM."))
        XCTAssertTrue(noise.contains("uncalibrated dBFS"))
        XCTAssertTrue(noise.contains("Not a sound camera and not ultrasonic."))

        let imager = try source("Beckify/Sensors/AcousticImagerView.swift")
        XCTAssertTrue(imager.contains("Not a Fluke acoustic camera, not ultrasonic beamforming, not a gas-leak locator, and not a calibrated SPL meter."))
        XCTAssertTrue(imager.contains("One microphone cannot locate a leak."))
        XCTAssertTrue(imager.contains("Not a leak position, not SPL, not ultrasonic."))

        // Both screens use the shared sensor disclaimer, and it still renders Theme.sensorDisclaimer.
        XCTAssertTrue(noise.contains("disclaimer: .sensor(extra:"), "Noise Meter lost its sensor disclaimer")
        XCTAssertTrue(imager.contains("disclaimer: .sensor(extra:"), "Acoustic Imager lost its sensor disclaimer")
        let support = try source("Beckify/Sensors/SensorSupport.swift")
        let disclaimer = try XCTUnwrap(Self.viewBody("SensorDisclaimer", in: support), "SensorDisclaimer body not found")
        XCTAssertTrue(disclaimer.contains("DisclaimerBanner(text: Theme.sensorDisclaimer)"), "SensorDisclaimer no longer shows the shared copy")
        XCTAssertTrue(disclaimer.contains("Text(extra)"), "SensorDisclaimer no longer shows the per-tool copy")
        let scaffold = try source("Beckify/Views/Components/ToolUX.swift")
        XCTAssertFalse(
            matches(#"case \.sensor\(let extra\):\s*SensorDisclaimer\(extra: extra\)"#, in: scaffold).isEmpty,
            "ToolScaffold no longer renders SensorDisclaimer for .sensor"
        )

        let theme = try source("Beckify/Theme/Theme.swift")
        XCTAssertTrue(theme.contains("Not a calibrated instrument. Not a legal sound-level meter"), "shared sensor disclaimer changed")
    }
}
