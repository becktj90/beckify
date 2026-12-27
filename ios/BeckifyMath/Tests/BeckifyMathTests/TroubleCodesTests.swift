@testable import BeckifyMath
import XCTest

final class TroubleCodesTests: XCTestCase {
    private func stored(_ reply: String) -> [String]? { TroubleCodes.decode(reply: reply, request: "03") }

    func testCodesFromAModernCar() {
        XCTAssertEqual(stored("43 02 03 00 01 28\r"), ["P0300", "P0128"])
        XCTAssertEqual(stored("4300\r\r"), [])
        // Two computers answer; the same code from both is one code.
        XCTAssertEqual(stored("43010420\r43020420C100\r"), ["P0420", "U0100"])
    }

    func testCodesFromAnOlderCarArePaddedWithZeros() {
        XCTAssertEqual(stored("43 01 71 00 00 00 00"), ["P0171"])
        XCTAssertEqual(stored("43000000000000"), [])
    }

    func testALongListArrivesInPieces() {
        let reply = "00A\r0:430401710174\r1:030004200000\r"
        XCTAssertEqual(stored(reply), ["P0171", "P0174", "P0300", "P0420"])
    }

    func testAnythingUnclearIsNotReportedAsNoCodes() {
        for reply in [
            "NO DATA", "", "SEARCHING...", "UNABLE TO CONNECT", "?", "410D00",
            "4302030001",                        // Two promised, one and a half sent.
            "4300\r43010",                        // One computer's answer was cut short.
            "00A\r0:430401710174\r",             // The second piece never came.
            "00A\r0:430401710174\r2:030004200000", // Out of order.
            "00A\r00A\r0:430401710174\r0:430401710174\r1:030004200000\r1:030004200000", // Two cars' worth, mixed.
            "4703030001280171",                  // The answer to the other question.
        ] {
            XCTAssertNil(stored(reply), reply)
        }
        XCTAssertEqual(TroubleCodes.decode(reply: "47010128", request: "07"), ["P0128"])
    }

    func testEveryKindOfCodeIsSpelledCorrectly() {
        XCTAssertEqual(stored("4304403581239A4AC100"), ["C0035", "B0123", "B1A4A", "U0100"])
        XCTAssertEqual(stored("43010AA6"), ["P0AA6"])
    }

    func testCodesAreExplainedInPlainWords() {
        let misfire = TroubleCodes.explain("P0302")
        XCTAssertEqual(misfire.meaning, "Cylinder 2 is misfiring")
        XCTAssertEqual(misfire.urgency, .now)
        XCTAssertEqual(TroubleCodes.explain("P0457").urgency, .later)
        XCTAssertTrue(TroubleCodes.explain("P0457").meaning.contains("fuel cap"))
        XCTAssertEqual(TroubleCodes.explain("P0AA6").urgency, .now)
    }

    func testAnUnknownCodeSaysOnlyWhatIsKnown() {
        XCTAssertEqual(TroubleCodes.explain("P0799").meaning, "A transmission fault")
        XCTAssertEqual(TroubleCodes.explain("P1ABC").meaning, "A code specific to your car's maker")
        XCTAssertEqual(TroubleCodes.explain("C0035").meaning, "A brake, steering or suspension fault")
        XCTAssertEqual(TroubleCodes.explain("P1ABC").urgency, .soon)
    }

    func testMostUrgentComeFirst() {
        XCTAssertEqual(TroubleCodes.sorted(["P0457", "P0420", "P0302"]).map(\.code), ["P0302", "P0420", "P0457"])
    }

    func testTheHeaderIsSetOnlyForCarsWhoseCycleChangesIt() {
        XCTAssertEqual(OBDCommandPlan.troubleCodeQueries(profile: .boltEV), ["ATSH 7DF", "03", "07"])
        XCTAssertEqual(OBDCommandPlan.troubleCodeQueries(profile: .generic), ["03", "07"])
    }

    func testALateAnswerIsNotTakenForTheNextReading() {
        XCTAssertTrue(OBDDecode.isLateReply("43010128", for: "010D"))
        XCTAssertTrue(OBDDecode.isLateReply("43010128", for: "07"))
        XCTAssertFalse(OBDDecode.isLateReply("43010128", for: "03"))
        XCTAssertFalse(OBDDecode.isLateReply("410D43", for: "010D"))
        XCTAssertTrue(OBDDecode.isLateReply("410D43", for: "03"))
    }
}
