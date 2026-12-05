import XCTest
@testable import BeckifyMath

/// #493: source-level lock on the in-app RF / sensor honesty copy, so a future edit cannot show a
/// fabricated Wi-Fi / cellular power number, drop the honesty banner above the gauges, call TCP RTT
/// "ping", or remove the uncalibrated / not-a-sound-camera disclaimers. Reads the committed SwiftUI
/// sources (the app target is not linked into BeckifyMath). Not a screenshot or device check.
final class SensorHonestyLockTests: XCTestCase {
    private func source(_ relative: String) throws -> String {
        let ios = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // BeckifyMathTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // BeckifyMath
            .deletingLastPathComponent() // ios
        return try String(contentsOf: ios.appendingPathComponent(relative), encoding: .utf8)
    }

    private func matches(_ pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            XCTFail("bad pattern \(pattern)")
            return []
        }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    /// Position of the first occurrence of `needle` inside the view's `var body` (not the model above it).
    private func bodyIndex(of needle: String, in text: String, viewStruct: String, file: StaticString = #filePath, line: UInt = #line) -> String.Index? {
        guard let view = text.range(of: "struct \(viewStruct): View"),
              let body = text.range(of: "var body: some View", range: view.upperBound..<text.endIndex),
              let hit = text.range(of: needle, range: body.upperBound..<text.endIndex) else {
            XCTFail("\(viewStruct) body lost \(needle)", file: file, line: line)
            return nil
        }
        return hit.lowerBound
    }

    private let rfViews = ["Beckify/Sensors/WiFiStatusView.swift", "Beckify/Sensors/CellularStatusView.swift"]

    func testWiFiPathShowsTheHonestyBannerAboveTheStrengthGauge() throws {
        let wifi = try source("Beckify/Sensors/WiFiStatusView.swift")
        let banner = bodyIndex(of: "RFHonestyBanner(", in: wifi, viewStruct: "WiFiStatusView")
        let gauge = bodyIndex(of: "WiFiStrengthGauge(", in: wifi, viewStruct: "WiFiStatusView")
        if let banner, let gauge { XCTAssertLessThan(banner, gauge, "Wi-Fi honesty banner must sit above the gauge") }
        XCTAssertTrue(wifi.contains(#"title: "No Wi‑Fi dBm on iOS""#))
        XCTAssertTrue(wifi.contains("App Store apps cannot read RSSI or dBm."))
        XCTAssertTrue(wifi.contains("Percent and four bars use Apple’s 0…1 signalStrength. Not dBm."))
    }

    func testCellularPathShowsTheHonestyBannerAboveTheGauges() throws {
        let cell = try source("Beckify/Sensors/CellularStatusView.swift")
        let banner = bodyIndex(of: "RFHonestyBanner(", in: cell, viewStruct: "CellularStatusView")
        let gauges = bodyIndex(of: "CellularNetworkGauges(", in: cell, viewStruct: "CellularStatusView")
        if let banner, let gauges { XCTAssertLessThan(banner, gauges, "Cellular honesty banner must sit above the gauges") }
        XCTAssertTrue(cell.contains(#"title: "No cellular dBm on iOS""#))
        XCTAssertTrue(cell.contains("App Store apps cannot read RSRP, RSRQ, SINR, RSSI, or bar-count"))
        XCTAssertTrue(cell.contains("Generation is the reported radio access technology, not RSRP. The other gauge is TCP connect time in milliseconds, not dBm."))
        XCTAssertTrue(cell.contains("It does not report RSRP, RSRQ, SINR, RSSI, or dBm."))
    }

    func testRFViewsNeverDisplayAPowerNumber() throws {
        for path in rfViews {
            let text = try source(path)
            // No result row labelled as a power / quality reading.
            let rows = matches(#"ResultRow\(\s*label:\s*"[^"]*(dBm|RSSI|RSRP|RSRQ|SINR|Signal strength)[^"]*""#, in: text)
            XCTAssertTrue(rows.isEmpty, "\(path) shows an RF power row: \(rows)")
            // No interpolated value rendered with a power unit, e.g. "\(rssi) dBm".
            let interpolated = matches(#"\\\([^)\n]*\)\s*(dBm|dB\b)"#, in: text)
            XCTAssertTrue(interpolated.isEmpty, "\(path) formats a number as dBm: \(interpolated)")
            // No private status-bar scraping or RSSI keys.
            for forbidden in ["UIStatusBar", "statusBarWindow", "signalStrengthBars", "kCTRegistration", "_RSSI"] {
                XCTAssertFalse(text.contains(forbidden), "\(path) references \(forbidden)")
            }
        }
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
            XCTAssertTrue(text.contains("TCP"), "\(path) must name the probe TCP")
            XCTAssertTrue(text.contains("Link quality (RTT)"), "\(path) must label the RTT card")
            // Every “ping” in a string literal must be negated (not ICMP ping / cannot … ping / … is not available).
            let literals = matches(#""(?:[^"\\\n]|\\.)*""#, in: text)
            for literal in literals where literal.range(of: #"\bping\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
                let negated = literal.range(
                    of: #"(not ICMP ping|cannot (send )?ICMP ping|ICMP ping is not available|Not ICMP ping)"#,
                    options: [.regularExpression, .caseInsensitive]
                ) != nil
                XCTAssertTrue(negated, "\(path) calls RTT a ping: \(literal.prefix(120))")
            }
        }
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

        let theme = try source("Beckify/Theme/Theme.swift")
        XCTAssertTrue(theme.contains("Not a calibrated instrument. Not a legal sound-level meter"), "shared sensor disclaimer changed")
    }
}
