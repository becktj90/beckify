import XCTest
@testable import BeckifyMath

final class ToolHowItWorksTests: XCTestCase {

    func testEveryKnownToolHasHowItWorksCopy() {
        let missing = ToolCalculationPolicy.knownToolIDs.filter { ToolHowItWorksCatalog.copy(forToolID: $0) == nil }
        XCTAssertTrue(
            missing.isEmpty,
            "Add ToolHowItWorksCatalog copy for: \(missing.sorted().joined(separator: ", "))"
        )
        XCTAssertEqual(ToolHowItWorksCatalog.coveredToolIDs.count, ToolCalculationPolicy.knownToolIDs.count)
    }

    /// The app cites the 2023 edition, which renumbered these.
    func testCopyUses2023SectionNumbers() throws {
        for id in ToolCalculationPolicy.knownToolIDs {
            let copy = try XCTUnwrap(ToolHowItWorksCatalog.copy(forToolID: id), id)
            let text = ([copy.summary, copy.context] + copy.bullets).joined(separator: " ")
            for old in ["Article 490", "220.42", "220.14(J)"] { XCTAssertFalse(text.contains(old), "\(id): \(old)") }
            XCTAssertNil(text.range(of: #"Table 430\.52(?!\(C\)\(1\))"#, options: .regularExpression), id)
            XCTAssertNil(text.range(of: #"Table 310\.15\(B\)\(1\)(?!\(1\))"#, options: .regularExpression), id)
        }
        XCTAssertEqual(NECAmpacityFactors.ambientCitation.articleOrTable, "Table 310.15(B)(1)(1)")
    }

    func testCopyIsShortAndScannable() {
        for id in ToolCalculationPolicy.knownToolIDs {
            guard let copy = ToolHowItWorksCatalog.copy(forToolID: id) else {
                XCTFail("missing \(id)")
                continue
            }
            XCTAssertFalse(copy.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, id)
            XCTAssertFalse(copy.context.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, id)
            XCTAssertLessThanOrEqual(copy.summary.count, 220, "\(id) summary is a wall of text")
            XCTAssertGreaterThanOrEqual(copy.summary.count, 36, "\(id) summary is too thin")
            XCTAssertLessThanOrEqual(copy.context.count, 160, "\(id) context is a wall of text")
            XCTAssertLessThanOrEqual(copy.bullets.count, 4, "\(id) has too many bullets")
            XCTAssertFalse(copy.bullets.isEmpty, "\(id) needs at least one honesty / assumption bullet")
            for bullet in copy.bullets {
                XCTAssertFalse(bullet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, id)
                XCTAssertLessThanOrEqual(bullet.count, 180, "\(id) bullet is a wall of text")
            }
        }
    }

    func testNoDuplicateSummaries() {
        let summaries = ToolCalculationPolicy.knownToolIDs.compactMap { ToolHowItWorksCatalog.copy(forToolID: $0)?.summary }
        XCTAssertEqual(Set(summaries).count, summaries.count, "two tools share the same how-it-works summary")
    }

    func testSensorCopyStatesPublicAPILimits() {
        let wifi = ToolHowItWorksCatalog.copy(forToolID: "wifiStatus")
        XCTAssertTrue(wifi?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("dBm") }) == true)
        XCTAssertTrue(wifi?.summary.localizedCaseInsensitiveContains("RTT") == true)
        XCTAssertTrue(wifi?.summary.localizedCaseInsensitiveContains("Online / Captive") == true)

        let cellular = ToolHowItWorksCatalog.copy(forToolID: "cellularStatus")
        XCTAssertTrue(cellular?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("RSRP") }) == true)
        XCTAssertTrue(cellular?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("invent") }) == true)
        XCTAssertTrue(cellular?.summary.localizedCaseInsensitiveContains("Online / Captive") == true)

        let ble = ToolHowItWorksCatalog.copy(forToolID: "bluetoothScan")
        XCTAssertTrue(ble?.summary.localizedCaseInsensitiveContains("CoreBluetooth") == true)
        XCTAssertTrue(ble?.summary.localizedCaseInsensitiveContains("radar") == true)
        XCTAssertTrue(ble?.summary.localizedCaseInsensitiveContains("activity") == true)
        XCTAssertTrue(ble?.context.localizedCaseInsensitiveContains("estimate") == true)
        XCTAssertTrue(ble?.context.localizedCaseInsensitiveContains("bearing") == true)
        XCTAssertTrue(ble?.context.localizedCaseInsensitiveContains("occupancy") == true)
        XCTAssertTrue(ble?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("angle-of-arrival") || $0.localizedCaseInsensitiveContains("AoA") }) == true)
        XCTAssertTrue(ble?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("ranging") || $0.localizedCaseInsensitiveContains("estimate") }) == true)
        XCTAssertTrue(ble?.bullets.contains(where: { $0.contains("Device count ≠ people") }) == true)

        let noise = ToolHowItWorksCatalog.copy(forToolID: "noiseMeter")
        XCTAssertTrue(noise?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("SLM") }) == true)
        XCTAssertTrue(noise?.summary.localizedCaseInsensitiveContains("dBFS") == true)

        let imager = ToolHowItWorksCatalog.copy(forToolID: "acousticImager")
        XCTAssertTrue(imager?.summary.localizedCaseInsensitiveContains("FFT") == true)
        XCTAssertTrue(imager?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("ultrasonic") }) == true)
        XCTAssertTrue(imager?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("Fluke") }) == true)
        XCTAssertTrue(imager?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("gas-leak") }) == true)
        XCTAssertTrue(imager?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("time activity") }) == true)
        XCTAssertTrue(imager?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("cannot place a leak") }) == true)
        XCTAssertTrue(imager?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("SPL") }) == true)

        let health = ToolHowItWorksCatalog.copy(forToolID: "deviceHealth")
        XCTAssertTrue(health?.summary.localizedCaseInsensitiveContains("Low Power") == true)
        XCTAssertTrue(health?.summary.localizedCaseInsensitiveContains("storage") == true)
        XCTAssertTrue(health?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("Battery Health") }) == true)
        XCTAssertTrue(health?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("invent") }) == true)
    }

    func testOperatorCopyAvoidsCourseWords() {
        let banned = ["textbook", "course", "homework", "teaching", "lab assignment"]
        for id in ToolCalculationPolicy.knownToolIDs {
            guard let copy = ToolHowItWorksCatalog.copy(forToolID: id) else { continue }
            let blob = ([copy.summary, copy.context] + copy.bullets).joined(separator: "\n").lowercased()
            for word in banned {
                XCTAssertFalse(blob.contains(word), "\(id) contains \(word)")
            }
        }
        for info in LabCatalog.infos {
            let blob = "\(info.title)\n\(info.blurb)".lowercased()
            for word in banned {
                XCTAssertFalse(blob.contains(word), "\(info.title) contains \(word)")
            }
        }
    }

    func testAllToolExplanationsDefaultCollapsed() {
        for id in ToolCalculationPolicy.knownToolIDs {
            XCTAssertFalse(ToolHowItWorksCatalog.defaultExpanded(forToolID: id), id)
        }
    }

    func testFoundationalExplanationsUsePlainLanguage() {
        let ohmsLaw = ToolHowItWorksCatalog.copy(forToolID: "ohmsLaw")
        XCTAssertTrue(ohmsLaw?.bullets.contains(where: { $0.contains("Voltage = current × resistance") }) == true)
        XCTAssertTrue(ohmsLaw?.context.localizedCaseInsensitiveContains("one resistor") == true)

        let voltageDivider = ToolHowItWorksCatalog.copy(forToolID: "voltageDivider")
        XCTAssertTrue(voltageDivider?.summary.localizedCaseInsensitiveContains("output voltage") == true)
        XCTAssertTrue(voltageDivider?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("connects to ground") }) == true)
    }

    func testConductorLengthHowItWorksMentionsMetalWeight() {
        let copy = ToolHowItWorksCatalog.copy(forToolID: "conductorLength")
        XCTAssertTrue(copy?.summary.localizedCaseInsensitiveContains("weight") == true)
        XCTAssertTrue(copy?.bullets.contains(where: { $0.contains("8.89") && $0.contains("2.70") }) == true)
        XCTAssertTrue(copy?.bullets.contains(where: { $0.localizedCaseInsensitiveContains("scale") }) == true)
    }

    func testUnknownIDHasNoCopy() {
        XCTAssertNil(ToolHowItWorksCatalog.copy(forToolID: "notARealTool"))
    }

    func testOCRCopyUsesHumanPhotoLanguage() {
        for id in ["panelDirectory", "motorNameplateOCR"] {
            guard let copy = ToolHowItWorksCatalog.copy(forToolID: id) else {
                XCTFail("missing \(id)")
                continue
            }
            let blobs = ([copy.summary, copy.context] + copy.bullets).joined(separator: " ")
            XCTAssertFalse(
                blobs.localizedCaseInsensitiveContains("photograph"),
                "\(id) how-it-works still says photograph"
            )
        }
        let plate = ToolHowItWorksCatalog.copy(forToolID: "motorNameplateOCR")
        XCTAssertTrue(plate?.summary.localizedCaseInsensitiveContains("take a picture") == true)
        let panel = ToolHowItWorksCatalog.copy(forToolID: "panelDirectory")
        XCTAssertTrue(panel?.summary.localizedCaseInsensitiveContains("take a picture") == true)
    }
}
