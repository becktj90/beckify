import XCTest
@testable import BeckifyMath

/// #492: lock the spoken strings for shared result rows and number fields. Linux logic check only;
/// VoiceOver, Voice Control, and Switch Control were not exercised on a device.
final class ToolAccessibilityTextTests: XCTestCase {
    // Voltage Drop result rows, as the view builds them (Format.volts / Format.percent).
    func testVoltageDropResultRowDefaultState() {
        XCTAssertEqual(
            ToolAccessibilityText.resultRow(label: "Voltage drop", value: "4.12 V", isStale: false),
            "Voltage drop: 4.12 volts"
        )
        XCTAssertEqual(
            ToolAccessibilityText.resultRow(label: "Drop", value: "3.43 %", isStale: false),
            "Drop: 3.43 percent"
        )
        XCTAssertEqual(
            ToolAccessibilityText.resultRow(label: "Receiving end", value: "115.88 V", isStale: false),
            "Receiving end: 115.88 volts"
        )
        XCTAssertEqual(
            ToolAccessibilityText.resultRow(label: "Recommended final", value: "10 AWG", isStale: false),
            "Recommended final: 10 AWG"
        )
    }

    func testVoltageDropResultRowStaleState() {
        XCTAssertEqual(
            ToolAccessibilityText.resultRow(label: "Voltage drop", value: "4.12 V", isStale: true),
            "Stale result. Voltage drop: 4.12 volts. Inputs changed — Calculate again."
        )
    }

    func testSpokenValueOnlyTouchesNumberPlusUnit() {
        XCTAssertEqual(ToolAccessibilityText.spokenValue("4.12 V (3.43 %)"), "4.12 volts (3.43 percent)")
        XCTAssertEqual(ToolAccessibilityText.spokenValue("1.20 kV"), "1.20 kilovolts")
        XCTAssertEqual(ToolAccessibilityText.spokenValue("600 µA"), "600 microamps")
        XCTAssertEqual(ToolAccessibilityText.spokenValue("4.7 kΩ"), "4.7 kilohms")
        XCTAssertEqual(ToolAccessibilityText.spokenValue("75 kVA"), "75 kilovolt-amperes")
        XCTAssertEqual(ToolAccessibilityText.spokenValue("0.0532 in²"), "0.0532 square inches")
        // Words and symbols that are not a number + unit stay as written.
        XCTAssertEqual(ToolAccessibilityText.spokenValue("NEC K-factor (Ch. 9 Table 8)"), "NEC K-factor (Ch. 9 Table 8)")
        XCTAssertEqual(ToolAccessibilityText.spokenValue("PASS"), "PASS")
        XCTAssertEqual(ToolAccessibilityText.spokenValue("Vespa"), "Vespa")
    }

    func testNumberFieldAnnouncesLabelUnitStateAndValidation() {
        let empty = ToolAccessibilityText.numberField(title: "Load current", unit: "A", text: "", optional: false, errorMessage: nil)
        XCTAssertEqual(empty, .init(label: "Load current, in amps", value: "Empty", hint: "Required."))

        let typed = ToolAccessibilityText.numberField(title: "One-way length", unit: "ft", text: " 150 ", optional: false, errorMessage: nil)
        XCTAssertEqual(typed.value, "150 feet")

        let optional = ToolAccessibilityText.numberField(title: "OCPD rating", unit: "A", text: "", optional: true, errorMessage: nil)
        XCTAssertEqual(optional.value, "Empty, optional")
        XCTAssertEqual(optional.hint, "Optional.")

        let invalid = ToolAccessibilityText.numberField(
            title: "Load current", unit: "A", text: "-3", optional: false,
            errorMessage: "Load current must be greater than zero."
        )
        XCTAssertEqual(invalid.hint, "Error: Load current must be greater than zero. Required.")

        let engineering = ToolAccessibilityText.numberField(title: "R1", unit: "Ω", text: "10k", optional: false, errorMessage: nil, acceptsEngineeringSuffixes: true)
        XCTAssertEqual(engineering.label, "R1, in ohms")
        XCTAssertTrue(engineering.hint.contains("Suffixes such as k"))

        let unitless = ToolAccessibilityText.numberField(title: "Conductor count", unit: "", text: "4", optional: false, errorMessage: nil)
        XCTAssertEqual(unitless.label, "Conductor count")
        XCTAssertEqual(unitless.value, "4")
    }

    func testStaleWordingIsShared() {
        XCTAssertEqual(ToolAccessibilityText.staleSuffix, "Inputs changed — Calculate again.")
        XCTAssertTrue(ToolAccessibilityText.staleActionHint.lowercased().contains("stale"))
    }
}
