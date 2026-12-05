import XCTest
@testable import BeckifyMath

/// #488: the App Store Description in `ios/docs/APP_STORE.md` must match the shipped iOS tool catalog,
/// and its honesty lines must stay. Guideline 2.3: a listing that claims a tool the binary lacks (or omits
/// the honest limits of an instrument) is a rejection / 1★ risk. Not an App Store Connect check.
final class AppStoreListingCatalogTests: XCTestCase {
    /// Listing bullet (start of the `• ` line) → shipped `ToolID` raw values it advertises.
    /// Adding a Description bullet or a catalog tool means updating this table on purpose.
    static let listingBulletTools: [String: [String]] = [
        // Field
        "Voltage Drop": ["voltageDrop"],
        "Conductor Cost Optimizer": ["conductorCost"],
        "Conductor Length by Resistance": ["conductorLength"],
        "Conduit fill": ["conduitFill"],
        "Equipment Grounding": ["equipmentGround"],
        "Flexible Cable Ampacity": ["flexibleCable"],
        "Cable Ladder": ["cableLadder"],
        "Motor full-load current": ["motorFLA"],
        "Motor Speed & Torque": ["motorSpeed"],
        "Motor Nameplate Analyzer": ["motorNameplate"],
        "Motor Nameplate OCR": ["motorNameplateOCR"],
        "Wire Size & Ampacity": ["wireAmpacity"],
        "Receptacle Selector": ["receptacleSelector"],
        "Receptacles per Circuit": ["receptacleCircuit"],
        "Short-circuit current, circular mils, load & demand factors": ["shortCircuit", "circularMils", "loadFactors"],
        "NEC Circuit Calculator": ["necCircuit"],
        "IS Loop Verifier": ["isLoopVerifier"],
        // Field → Power
        "Power —": ["power"],
        "Three-Phase Power": ["threePhasePower"],
        "Transformer sizing": ["transformer"],
        "Tap-Changer Calculator": ["tapChanger"],
        "Power-factor correction": ["powerFactor"],
        "Harmonics (THD)": ["harmonicsTHD"],
        "Battery Bank Sizing": ["batteryBank"],
        "Solar Design Wizard": ["solarDesign"],
        "UPS / On-site Power": ["upsSizing"],
        // Field → Controls
        "Signal scaling (4–20 mA), Modbus address forms, PLC timer presets": ["signalScaling", "modbusAddress", "plcTimer"],
        "E-Bus / Rack Current": ["rackCurrent"],
        "Control Systems": ["controlSystems"],
        "Phasors & Impedance": ["phasorImpedance"],
        "UL 508A Panel Lab": ["ul508aPanelLab"],
        "Control Strategies": ["controlStrategies"],
        "Switchgear Logic Lab": ["switchgearLogicLab"],
        // Field → Magnetics & Fields
        "Magnetics Lab": ["magneticsLab"],
        "EM Fields": ["emFields"],
        // Field → Analysis
        "Statistics": ["statistics"],
        // Toolkit → Basics
        "Ohm's Law": ["ohmsLaw"],
        "Voltage divider": ["voltageDivider"],
        "Series / parallel": ["seriesParallel"],
        "Resistor color code": ["resistorColor"],
        "Frequency, period": ["frequencyWave"],
        "LED current-limiting resistor and RC time constant": ["ledRC"],
        "555 timer": ["timer555"],
        "Unit converter": ["unitConverter"],
        // Toolkit → Bench
        "Electronics Lab": ["electronicsLab"],
        "Reactance & resonance, Magnetic Circuit": ["reactance", "magneticCircuit"],
        "Transient Circuits": ["transientCircuit"],
        "Fiber Link / NA and Gaussian Beam": ["fiberLink", "gaussianBeam"],
        "Semiconductor I-V": ["diodeIV"],
        "Analog Design Workbench": ["analogWorkbench"],
        "Noise & SNR": ["noiseSNR"],
        "Linear / LDO Regulator": ["linearRegulator"],
        "Instrumentation Amp": ["instrumentationAmp"],
        "ADC / DAC & Sampling": ["adcDac"],
        "RF Power & Link": ["rfLink"],
        "Number Base Converter": ["numberBase"],
        "Heater Design Wizard": ["heaterDesign"],
        "Solenoid Design Wizard": ["solenoidDesign"],
        "EMP / EMC Shielding": ["empEmc"],
        "E-Bike Torque / RPM": ["eBikeTorqueRPM"],
        "Sprocket Ratio Designer": ["eBikeSprocket"],
        "Range Estimator": ["eBikeRange"],
        "Battery Pack Designer": ["eBikePackDesigner"],
        "Nickel Strip": ["nickelStrip"],
        // Field → Code & Safety
        "Lightning Protection": ["lightningProtection"],
        "Hazardous Locations": ["hazardousLocations"],
        // Reference
        "Reference Library": ["referenceLibrary"],
        "Crew Talk": ["spanishTranslator"],
        "Panel Directory": ["panelDirectory"],
        "Load Calculation Worksheet": ["loadWorksheet"],
        "Cable Schedule Generator": ["cableSchedule"],
        // Field → Instruments
        "Wi-Fi path": ["wifiStatus"],
        "Cellular path": ["cellularStatus"],
        "BLE scanner": ["bluetoothScan"],
        "Noise meter": ["noiseMeter"],
        "Acoustic Imager": ["acousticImager"],
        "RigScope": ["setupCheck"],
        "Bubble level": ["bubbleLevel"],
        "Magnetometer": ["magnetometer"],
        "Barometer": ["barometer"],
        "Stillness Anomaly Watch": ["stillnessWatch"],
        "g-force snapshot": ["motionSnapshot"],
        "Coupled Vibration": ["coupledVibration"],
        "Position (GPS)": ["fieldPosition"],
        "Device Health": ["deviceHealth"],
    ]

    /// Ids kept in `ToolID` for saved jobs only; not in the catalog and never listed.
    static let retiredToolIDs: Set<String> = ["breathFlute"]

    /// Off-grid deep-link ids (`hiddenTools`). The listing names them only as "not listed" / part of another tool.
    static let hiddenToolIDs: Set<String> = ["powerWizard", "phasorDiagram"]

    /// Closing Description paragraph. Checked verbatim so dropping "not" cannot pass.
    static let designAidDisclaimer = "This app is a design aid. It is not a PE stamp, an AEE stamp, a permit, an inspection, a calibrated instrument, or a substitute for the National Electrical Code, AS/NZS 3000, AS/NZS 3008, or a qualified engineer."

    /// The one allowed LQR / Kalman sentence in the Description.
    static let websiteOnlyDisclaimer = "State-space LQR/Kalman design stays on the website."

    /// Website-only studios. The app listing must not claim them as in-app tools.
    static let websiteOnlyTerms = ["LQR", "Kalman"]

    private func bulletKey(for bullet: String) -> String? {
        Self.listingBulletTools.keys
            .filter { bullet.hasPrefix($0) }
            .max { $0.count < $1.count }
    }

    func testCatalogSourceParsesAndMatchesKnownToolIDs() throws {
        let catalog = try RepoSourceFixtures.catalog()
        XCTAssertGreaterThan(catalog.listed.count, 80, "catalog parse broke")
        XCTAssertEqual(Set(catalog.hidden.map(\.id)), Self.hiddenToolIDs)
        let listedIDs = catalog.listed.map(\.id)
        XCTAssertEqual(Set(listedIDs).count, listedIDs.count, "duplicate ToolDefinition ids")
        XCTAssertEqual(
            Set(catalog.toolIDCases),
            Set(listedIDs).union(Self.hiddenToolIDs).union(Self.retiredToolIDs),
            "every ToolID is listed, hidden, or retired"
        )
        XCTAssertEqual(
            Set(ToolCalculationPolicy.knownToolIDs),
            Set(catalog.toolIDCases).subtracting(Self.retiredToolIDs),
            "BeckifyMath knownToolIDs drifted from the app ToolID enum"
        )
    }

    func testEveryListingBulletIsAShippedTool() throws {
        let catalog = try RepoSourceFixtures.catalog()
        let listedIDs = Set(catalog.listed.map(\.id))
        let bullets = try RepoSourceFixtures.listingBullets()
        XCTAssertGreaterThan(bullets.count, 60, "Description bullet parse broke")

        var seenKeys: [String: Int] = [:]
        for bullet in bullets {
            guard let key = bulletKey(for: bullet) else {
                XCTFail("APP_STORE.md bullet is not mapped to a shipped tool (map it or remove the claim): \(bullet.prefix(80))")
                continue
            }
            seenKeys[key, default: 0] += 1
            for id in Self.listingBulletTools[key] ?? [] {
                XCTAssertTrue(listedIDs.contains(id), "listing claims \(id) (\(key)) but the app catalog does not ship it")
            }
        }
        for key in Self.listingBulletTools.keys.sorted() {
            XCTAssertEqual(seenKeys[key], 1, "expected exactly one Description bullet starting with “\(key)”")
        }
    }

    func testEveryShippedToolIsListed() throws {
        let catalog = try RepoSourceFixtures.catalog()
        let advertised = Set(Self.listingBulletTools.values.flatMap { $0 })
        let unlisted = Set(catalog.listed.map(\.id)).subtracting(advertised).sorted()
        XCTAssertTrue(unlisted.isEmpty, "shipped tools missing from the APP_STORE.md Description: \(unlisted.joined(separator: ", "))")
        XCTAssertTrue(advertised.isDisjoint(with: Self.retiredToolIDs), "listing advertises a retired tool")
        XCTAssertTrue(advertised.isDisjoint(with: Self.hiddenToolIDs), "listing advertises an off-grid tool")
    }

    func testWebsiteOnlyStudiosAreNotClaimedInTheAppListing() throws {
        let catalog = try RepoSourceFixtures.catalog()
        // Hidden deep-link titles count too: they appear in saved-job screens and navigation titles.
        let ids = (catalog.toolIDCases + catalog.listed.map(\.title) + catalog.hidden.map(\.title)).map { $0.lowercased() }
        for term in Self.websiteOnlyTerms + ["MPC"] {
            XCTAssertFalse(ids.contains { $0.contains(term.lowercased()) }, "\(term) is website-only; no in-app tool id/title")
        }
        for bullet in try RepoSourceFixtures.listingBullets() {
            let title = bullet.components(separatedBy: " — ").first ?? bullet
            for term in Self.websiteOnlyTerms + ["MPC"] {
                XCTAssertFalse(title.contains(term), "listing bullet title claims \(term): \(title)")
            }
        }
        // The only allowed LQR / Kalman mention is the exact website-only sentence; any other wording fails.
        let description = try RepoSourceFixtures.listingDescription()
        XCTAssertTrue(description.contains(Self.websiteOnlyDisclaimer), "Description lost the website-only LQR/Kalman sentence")
        let remainder = description.replacingOccurrences(of: Self.websiteOnlyDisclaimer, with: "")
        for term in Self.websiteOnlyTerms {
            XCTAssertFalse(remainder.contains(term), "\(term) may only appear in “\(Self.websiteOnlyDisclaimer)”")
        }
    }

    // MARK: - Honesty strings

    private func bullet(_ key: String) throws -> String {
        let match = try RepoSourceFixtures.listingBullets().first { bulletKey(for: $0) == key }
        return try XCTUnwrap(match, "missing Description bullet \(key)")
    }

    func testListingKeepsRFHonestyLines() throws {
        let wifi = try bullet("Wi-Fi path")
        XCTAssertTrue(wifi.contains("will not invent dBm"), "Wi-Fi Path must say it will not invent dBm")
        XCTAssertTrue(wifi.contains("not ICMP ping"), "Wi-Fi RTT must not be called ping")

        let cellular = try bullet("Cellular path")
        XCTAssertTrue(cellular.contains("RSRP, RSRQ, SINR, RSSI, or dBm; this tool will not invent those"))
        XCTAssertTrue(cellular.contains("not RSRP"), "radio-generation gauge must not read as RSRP")
        XCTAssertTrue(cellular.contains("labeled as not measured on this device"), "RSRP reference bands must be marked not measured")

        let doc = try RepoSourceFixtures.appStoreDoc()
        XCTAssertTrue(doc.contains("never fabricated RSRP"), "Cellular limitation section must keep the never-fabricated line")
    }

    func testListingKeepsInstrumentHonestyLines() throws {
        let conductor = try bullet("Conductor Length by Resistance")
        XCTAssertTrue(conductor.lowercased().contains("not a tdr"), "Conductor Length must say it is not a TDR")
        let howItWorks = try XCTUnwrap(ToolHowItWorksCatalog.copy(forToolID: "conductorLength"))
        XCTAssertTrue(howItWorks.bullets.joined(separator: " ").contains("Not a TDR"), "in-app Conductor Length copy must keep “Not a TDR”")

        let noise = try bullet("Noise meter")
        XCTAssertTrue(noise.contains("uncalibrated dBFS"))
        XCTAssertTrue(noise.contains("not dB SPL"))

        let imager = try bullet("Acoustic Imager")
        XCTAssertTrue(imager.contains("Not a Fluke acoustic camera"))
    }

    func testListingDoesNotClaimOutdoorModeOrACalibratedSLM() throws {
        let description = try RepoSourceFixtures.listingDescription()
        let lower = description.lowercased()
        for phrase in ["outdoor mode", "high-contrast mode", "high contrast mode", "sunlight mode", "glove mode"] {
            XCTAssertFalse(lower.contains(phrase), "listing claims a mode the app does not ship: \(phrase)")
        }
        // "Sound level meter" / "SLM" may only appear with the negation attached to the term itself
        // ("Not an SLM", "not a calibrated sound level meter"); an unrelated earlier "not" does not count.
        let ns = description as NSString
        let term = try NSRegularExpression(pattern: #"(?i)\b(SLM|sound level meter)\b"#)
        let negated = try NSRegularExpression(pattern: #"(?i)\bnot (an? )?(calibrated |class [12] )?$"#)
        for hit in term.matches(in: description, range: NSRange(location: 0, length: ns.length)) {
            let from = max(0, hit.range.location - 30)
            let before = ns.substring(with: NSRange(location: from, length: hit.range.location - from))
            let attached = negated.firstMatch(in: before, range: NSRange(location: 0, length: (before as NSString).length)) != nil
            XCTAssertTrue(attached, "listing claims an SLM without an attached negation: …\(before)\(ns.substring(with: hit.range))")
        }
        // The closing design-aid paragraph must survive intact (its negation included).
        XCTAssertTrue(
            description.contains(Self.designAidDisclaimer),
            "Description lost the closing design-aid disclaimer"
        )
    }
}
