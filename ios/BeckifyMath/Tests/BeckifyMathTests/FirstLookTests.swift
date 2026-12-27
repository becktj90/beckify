import XCTest
@testable import BeckifyMath

/// Things an electrician notices in the first minute with the app.
final class FirstLookTests: XCTestCase {
    // MARK: Words and labels

    func testOrdinals() {
        XCTAssertEqual([1, 2, 3, 4, 5, 11, 12, 13, 21, 22, 23, 111, 113].map(EnglishOrdinal.text),
                       ["1st", "2nd", "3rd", "4th", "5th", "11th", "12th", "13th", "21st", "22nd", "23rd", "111th", "113th"])
    }

    /// Capital letters turn µᵣ into Mᵣ, θJA into ΘJA and Vin into VIN, which are different symbols.
    func testFieldLabelsKeepSymbols() {
        XCTAssertEqual(FieldLabel.caps("Load current"), "LOAD CURRENT")
        XCTAssertEqual(FieldLabel.caps("Relative permeability µᵣ"), "RELATIVE PERMEABILITY µᵣ")
        XCTAssertEqual(FieldLabel.caps("Package θJA (free air)"), "PACKAGE θJA (FREE AIR)")
        XCTAssertEqual(FieldLabel.caps("Temperature coefficient α"), "TEMPERATURE COEFFICIENT α")
        XCTAssertEqual(FieldLabel.caps("Ideality factor n"), "IDEALITY FACTOR n")
        XCTAssertEqual(FieldLabel.caps("Core index n₁"), "CORE INDEX n₁")
        XCTAssertEqual(FieldLabel.caps("Voc"), "Voc")
        XCTAssertEqual(FieldLabel.caps("Vin"), "Vin")
        XCTAssertEqual(FieldLabel.caps("Uniform $/kft"), "UNIFORM $/kft")
        XCTAssertEqual(FieldLabel.caps("Motor VA, all motors"), "MOTOR VA, ALL MOTORS")
        XCTAssertEqual(FieldLabel.caps("Is a wire in the run"), "IS A WIRE IN THE RUN")
    }

    func testLongResultTextGoesUnderItsLabel() {
        XCTAssertFalse(ToolLayoutPolicy.stacksLabelAndValue(accessibilitySize: false, value: "100 A"))
        XCTAssertFalse(ToolLayoutPolicy.stacksLabelAndValue(accessibilitySize: false, value: "Provisional — next 240.6(A) device 100 A from 95.0 A"))
        XCTAssertTrue(ToolLayoutPolicy.stacksLabelAndValue(accessibilitySize: false, value: "Two equal conductors joined at the far end; meter across the near ends; one-way distance = total path ÷ 2"))
        XCTAssertTrue(ToolLayoutPolicy.stacksLabelAndValue(accessibilitySize: true, value: "100 A"))
    }

    func testTimeAxisUsesReadableUnits() {
        XCTAssertEqual(PlotTimeScale.fitting(2e-6), PlotTimeScale(unit: "µs", perSecond: 1e6))
        XCTAssertEqual(PlotTimeScale.fitting(0.0333), PlotTimeScale(unit: "ms", perSecond: 1e3))
        XCTAssertEqual(PlotTimeScale.fitting(3), PlotTimeScale(unit: "s", perSecond: 1))
        XCTAssertEqual(PlotTimeScale.fitting(4e-9), PlotTimeScale(unit: "ns", perSecond: 1e9))
        XCTAssertEqual(PlotTimeScale.fitting(0), PlotTimeScale(unit: "s", perSecond: 1))
    }

    /// The App Store turns down apps that say they aren't finished.
    func testNothingSaysItIsUnfinished() throws {
        var texts = RoomRigListeningPurpose.allCases.flatMap { [$0.scoreTargetLabel, $0.targetCurveNote] } + [RoomRigTestCopy.purposeHelp]
        for id in ToolCalculationPolicy.knownToolIDs {
            let copy = try XCTUnwrap(ToolHowItWorksCatalog.copy(forToolID: id), id)
            texts += [copy.summary, copy.context] + copy.bullets
        }
        for text in texts {
            for phrase in ["future score", "scored yet", "in this build", "coming soon", "PR1", "CTCarrier", "FileManager", "eleven_v3", "/api/"] {
                XCTAssertFalse(text.localizedCaseInsensitiveContains(phrase), "\(phrase): \(text)")
            }
        }
    }

    // MARK: Answers

    func testABalancedPhasorSetAddsToZero() throws {
        let r = try PhasorSum.resultant(of: [
            Phasor(id: 0, label: "1", magnitude: 120, angleDegrees: 0),
            Phasor(id: 1, label: "2", magnitude: 120, angleDegrees: -120),
            Phasor(id: 2, label: "3", magnitude: 120, angleDegrees: -240),
        ])
        XCTAssertEqual(r.resultantMagnitude, 0)
        XCTAssertEqual(r.resultantAngleDegrees, 0)
        let small = try PhasorSum.resultant(of: [
            Phasor(id: 0, label: "1", magnitude: 120, angleDegrees: 0),
            Phasor(id: 1, label: "2", magnitude: 119.999, angleDegrees: 180),
        ])
        XCTAssertEqual(small.resultantMagnitude, 0.001, accuracy: 1e-9)
    }

    func testTapErrorIsExactlyZeroAtNominal() throws {
        let r = try TapChanger.solve(measuredSecondaryVolts: 456, currentTapPercent: 0)
        XCTAssertEqual(r.positions.first(where: \.isRecommended)?.errorVolts, 0)
        // A 13.2 kV / 208 V unit reading 198 V on the center tap.
        let small = try TapChanger.solve(measuredSecondaryVolts: 198, currentTapPercent: 0, nominalPrimaryVolts: 13_200, nominalSecondaryVolts: 208)
        XCTAssertEqual(small.recommendedTapPercent, -5)
        XCTAssertEqual(small.recommendedSecondaryVolts, 198 / 0.95, accuracy: 1e-6)
        XCTAssertEqual(small.impliedPrimaryVolts, 198 * 13_200 / 208, accuracy: 1e-6)
    }

    // MARK: Motor nameplate

    /// 27 A is a 230 V reading. Entered beside 460 V it would set the overload at twice the motor's current.
    func testNameplateCurrentThatBelongsToTheOtherVoltage() throws {
        let wrong = try MotorNameplate.analyze(fla: 27, phases: 3, horsepower: 10, volts: 460, serviceFactor: 1.15)
        let note = try XCTUnwrap(wrong.nameplateNote)
        XCTAssertTrue(note.contains("14 A"), note)
        XCTAssertTrue(note.contains("230 V"), note)
        XCTAssertTrue(note.contains("28 A"), note)
        XCTAssertNil(try MotorNameplate.analyze(fla: 12.5, phases: 3, horsepower: 10, volts: 460, serviceFactor: 1.15).nameplateNote)
        // An 8-pole motor draws somewhat more than the table. That is normal.
        XCTAssertNil(try MotorNameplate.analyze(fla: 17, phases: 3, horsepower: 10, volts: 460, serviceFactor: 1.15).nameplateNote)
        XCTAssertNotNil(try MotorNameplate.analyze(fla: 12.5, phases: 3, horsepower: 10, volts: 230, serviceFactor: 1.15).nameplateNote)
    }

    /// A 7.5 kW plate is a 10 HP motor (10.05 by arithmetic), so the table still applies.
    func testMetricNameplatesFindTheirHorsepowerRow() throws {
        for (kw, hp, amps) in [(7.5, "10", 14.0), (5.5, "7-1/2", 11), (11, "15", 21), (0.75, "1", 2.1), (22, "30", 40)] {
            let r = try MotorNameplate.analyze(fla: amps * 0.9, phases: 3, kilowatts: kw, volts: 460)
            XCTAssertEqual(r.tableFullLoadAmps, amps, "\(kw) kW")
            XCTAssertTrue(r.sizingCurrentBasis.contains("\(hp) HP"), r.sizingCurrentBasis)
        }
        // 4 kW is 5.4 HP, which has no row of its own.
        XCTAssertThrowsError(try MotorNameplate.analyze(fla: 7, phases: 3, kilowatts: 4, volts: 460))
    }

    // MARK: Intrinsic safety

    private func loop(po: Double? = nil, pi: Double? = nil) throws -> ISLoopResult {
        try ISLoopVerifier.verify(
            barrierVoc: 24, barrierIsc: 0.1, barrierCa: 0.5e-6, barrierLa: 5e-3,
            deviceVmax: 30, deviceImax: 0.15, deviceCi: 20e-9, deviceLi: 1e-3,
            cableCapacitance: 50e-9, cableInductance: 1e-3,
            barrierPo: po, devicePi: pi
        )
    }

    /// Voltage and current can both pass while the device is still given more power than its rating.
    func testLoopPowerIsCheckedWhenTheRatingIsKnown() throws {
        let unknown = try loop()
        XCTAssertNil(unknown.powerOK)
        XCTAssertTrue(unknown.isSafe)

        // A resistive barrier delivers at most Voc × Isc / 4 = 0.6 W.
        let good = try loop(pi: 1.0)
        XCTAssertEqual(good.barrierPower, 0.6, accuracy: 1e-12)
        XCTAssertEqual(good.powerOK, true)
        XCTAssertTrue(good.isSafe)

        let bad = try loop(pi: 0.5)
        XCTAssertEqual(bad.powerOK, false)
        XCTAssertFalse(bad.isSafe)
        XCTAssertTrue(bad.voltageOK && bad.currentOK && bad.capacitanceOK && bad.inductanceOK)

        // The barrier's own marked Po wins over the estimate.
        XCTAssertEqual(try loop(po: 0.4, pi: 0.5).powerOK, true)
        XCTAssertThrowsError(try loop(po: -1, pi: 0.5))
    }

    // MARK: Largest text

    /// A title with “optional” and “check” beside it breaks into single letters, and a pill button
    /// around several lines of text turns into an egg.
    func testLargestTextGivesTitlesAndButtonsRoom() {
        XCTAssertTrue(ToolLayoutPolicy.stacksFieldTitle(accessibilitySize: true))
        XCTAssertFalse(ToolLayoutPolicy.stacksFieldTitle(accessibilitySize: false))
        XCTAssertTrue(ToolLayoutPolicy.usesSquareButtons(accessibilitySize: true))
        XCTAssertFalse(ToolLayoutPolicy.usesSquareButtons(accessibilitySize: false))
        XCTAssertTrue(ToolLayoutPolicy.showsIconOnlyShare(accessibilitySize: true))
        XCTAssertFalse(ToolLayoutPolicy.showsIconOnlyShare(accessibilitySize: false))
    }

    // MARK: Numbers

    func testAmpsDropAPointZero() {
        XCTAssertEqual(FormatTrace.amps(60), "60 A")
        XCTAssertEqual(FormatTrace.amps(35), "35 A")
        XCTAssertEqual(FormatTrace.amps(8), "8 A")
        XCTAssertEqual(FormatTrace.amps(31.25), "31.3 A")
        XCTAssertEqual(FormatTrace.amps(4.8), "4.8 A")
        XCTAssertEqual(FormatTrace.amps(112.5), "112.5 A")
    }

    /// The same prices must read as the same inputs, or the answer says “Calculate again” right
    /// after Calculate. The saved text can list them in any order, and “{}” means none.
    func testSavedPricesReadTheSameInAnyOrder() {
        XCTAssertEqual(ConductorCost.priceKey(savedJSON: ""), "")
        XCTAssertEqual(ConductorCost.priceKey(savedJSON: "{}"), "")
        XCTAssertEqual(ConductorCost.priceKey(savedJSON: "not json"), "")
        let one = ConductorCost.priceKey(savedJSON: #"{"4":410,"1/0":950.5}"#)
        XCTAssertEqual(one, ConductorCost.priceKey(savedJSON: #"{"1/0":950.5,"4":410}"#))
        XCTAssertNotEqual(one, ConductorCost.priceKey(savedJSON: #"{"1/0":950.5,"4":411}"#))
        XCTAssertFalse(one.isEmpty)
    }

    // MARK: Words only a programmer would know

    func testScreensDoNotNameAppleCode() throws {
        let ios = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let words = [
            "signalStrength", "CMAltimeter", "CoreMotion", "NEHotspotNetwork", "usesCellular", "CMMotion",
            "CTCarrier", "CTTelephony", "NWPathMonitor", "UserDefaults", "AVAudio", "CoreBluetooth", "JSON contract",
        ]
        var found: [String] = []
        for folder in ["Beckify", "BeckifyMath/Sources"] {
            let files = FileManager.default.enumerator(at: ios.appendingPathComponent(folder), includingPropertiesForKeys: nil)
            while let url = files?.nextObject() as? URL {
                guard url.pathExtension == "swift" else { continue }
                let code = SensorHonestyLockTests.strippingComments(try String(contentsOf: url, encoding: .utf8))
                for (index, line) in code.components(separatedBy: "\n").enumerated() {
                    for text in Self.sentences(in: line) {
                        for word in words where text.contains(word) {
                            found.append("\(url.lastPathComponent) line \(index + 1): \(word) in “\(text.prefix(80))”")
                        }
                    }
                }
            }
        }
        XCTAssertEqual(found, [], found.joined(separator: "\n"))
    }

    /// The quoted texts on a line that hold a space, which is what a person reads. Keys and
    /// identifiers have none. `\(…)` parts are code and are left out.
    private static func sentences(in line: String) -> [String] {
        line.components(separatedBy: "\"").enumerated()
            .filter { $0.offset % 2 == 1 }
            .map { part in
                part.element.replacingOccurrences(of: #"\\\([^)]*\)*"#, with: "", options: .regularExpression)
            }
            .filter { $0.contains(" ") || $0.hasPrefix("CM") }
    }
}
