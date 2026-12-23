import XCTest
@testable import BeckifyMath

final class QuickEntryTests: XCTestCase {
    func testVoltageDropSentence() {
        let entry = QuickEntry.parse("Voltage drop 20A 120 V 150 ft 1 phase")
        XCTAssertEqual(entry?.kind, .voltageDrop)
        XCTAssertEqual(entry?.values, [.amps: "20", .volts: "120", .feet: "150"])
        XCTAssertEqual(entry?.system, .singlePhase)
        XCTAssertEqual(entry?.ignored, [])
    }

    func testMotorAndWireAndOhms() {
        XCTAssertEqual(QuickEntry.parse("7-1/2 hp motor 460v 3ph")?.values, [.horsepower: "7-1/2", .volts: "460"])
        XCTAssertEqual(QuickEntry.parse("wire size for 95 amps")?.kind, .wireAmpacity)
        XCTAssertEqual(QuickEntry.parse("12V 4 ohm")?.kind, .ohmsLaw)
        XCTAssertEqual(QuickEntry.parse("vd 48vdc 10a 1,200ft")?.values, [.volts: "48", .amps: "10", .feet: "1200"])
        XCTAssertEqual(QuickEntry.parse("vd 48vdc 10a")?.system, .dc)
    }

    func testNeverGuesses() {
        // Ordinary searches are left alone.
        XCTAssertNil(QuickEntry.parse("voltage drop"))
        XCTAssertNil(QuickEntry.parse("table 310.16"))
        XCTAssertNil(QuickEntry.parse("12 awg"))
        XCTAssertNil(QuickEntry.parse("120v"))
        // Unknown prefixes and conflicts are reported, not read as base units.
        XCTAssertEqual(QuickEntry.parse("voltage drop 4.16kV 20a")?.values, [.amps: "20"])
        XCTAssertEqual(QuickEntry.parse("voltage drop 4.16kV 20a")?.ignored, ["4.16kv"])
        XCTAssertEqual(QuickEntry.parse("drop 120v 240v 20a")?.values, [.amps: "20"])
        XCTAssertNil(QuickEntry.parse("drop 10-20a"))
        XCTAssertNil(QuickEntry.parse("drop 500ma"))
    }
}
