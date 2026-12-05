import XCTest
@testable import BeckifyMath

/// #490: a missing trade size, conductor size, or insulation row is an explicit unavailable state,
/// never a fill computed from a fallback row.
final class ConduitFillNoSubstituteTests: XCTestCase {
    private func assertNotListed(
        _ body: () throws -> ConduitFillResult,
        contains fragments: [String],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try body(), file: file, line: line) { error in
            guard case CalcError.notListed(let message) = error else {
                return XCTFail("expected notListed, got \(error)", file: file, line: line)
            }
            for fragment in fragments {
                XCTAssertTrue(message.contains(fragment), "“\(message)” should mention \(fragment)", file: file, line: line)
            }
            XCTAssertTrue(message.contains("will not substitute"), file: file, line: line)
        }
    }

    func testMissingTradeSizeForRacewayThrowsInsteadOfUsingAnotherBore() {
        // ENT stops at 2 in; EMT stops at 4 in. Neither may fall back to the nearest or smallest bore.
        assertNotListed({
            try ConduitFill.calculate(groups: [ConduitFillGroup(quantity: 3, size: "12")], raceway: .ent, tradeSize: "2-1/2")
        }, contains: ["2-1/2 in", "ENT", "Table 4"])
        assertNotListed({
            try ConduitFill.calculate(groups: [ConduitFillGroup(quantity: 3, size: "12")], raceway: .emt, tradeSize: "5")
        }, contains: ["5 in", "EMT"])
        // The nipple (60 %) path is no exception.
        assertNotListed({
            try ConduitFill.calculate(groups: [ConduitFillGroup(quantity: 3, size: "12")], raceway: .ent, tradeSize: "3", nipple: true)
        }, contains: ["3 in", "ENT"])
    }

    func testMissingConductorSizeThrowsForEveryInsulation() {
        for insulation in ConductorInsulationKind.allCases {
            assertNotListed({
                try ConduitFill.calculate(
                    groups: [ConduitFillGroup(quantity: 3, size: "2000", insulation: insulation)],
                    raceway: .emt,
                    tradeSize: "4"
                )
            }, contains: ["Size 2000", insulation.displayName, "Table 5"])
        }
        // A metric size handed over from AS/NZS mode has no NEC Table 5 row either.
        assertNotListed({
            try ConduitFill.calculate(groups: [ConduitFillGroup(quantity: 2, size: "16mm²")], raceway: .pvc40, tradeSize: "1")
        }, contains: ["16mm²", "Table 5"])
    }

    func testOneMissingGroupInAMixedFillFailsTheWholeFill() {
        assertNotListed({
            try ConduitFill.calculate(
                groups: [
                    ConduitFillGroup(quantity: 3, size: "3/0", insulation: .thhn),
                    ConduitFillGroup(quantity: 1, size: "1500", insulation: .xhhw),
                ],
                raceway: .emt,
                tradeSize: "2"
            )
        }, contains: ["1500", "XHHW"])
        XCTAssertThrowsError(try ConduitFill.totalArea(groups: [ConduitFillGroup(quantity: 1, size: "1500", insulation: .rhw)]))
        XCTAssertThrowsError(try ConduitFill.suggestedTradeSize(groups: [ConduitFillGroup(quantity: 1, size: "1500")]))
    }

    func testAvailabilityNoticesMatchTheThrownMessageAndStaySilentWhenListed() throws {
        XCTAssertNil(ConduitFillAvailability.tradeNotice(raceway: .emt, trade: "3/4"))
        XCTAssertNil(ConduitFillAvailability.conductorNotice(size: "12", insulation: .xhhw))
        XCTAssertTrue(ConduitFillAvailability.notices(groups: [ConduitFillGroup(quantity: 4, size: "12")], raceway: .emt, trade: "3/4").isEmpty)

        let notices = ConduitFillAvailability.notices(
            groups: [
                ConduitFillGroup(quantity: 1, size: "2000", insulation: .thhn),
                ConduitFillGroup(quantity: 1, size: "2000", insulation: .thhn),
            ],
            raceway: .ent,
            trade: "4"
        )
        XCTAssertEqual(notices.count, 2, "one conductor notice (de-duplicated) and one trade notice")

        let trade = try XCTUnwrap(ConduitFillAvailability.tradeNotice(raceway: .ent, trade: "4"))
        XCTAssertTrue(trade.contains("1/2–2 in"), "lists what ENT does have: \(trade)")
        XCTAssertThrowsError(
            try ConduitFill.calculate(groups: [ConduitFillGroup(quantity: 1, size: "12")], raceway: .ent, tradeSize: "4")
        ) { error in
            XCTAssertEqual(error as? CalcError, .notListed(trade), "view notice and calculate error are the same text")
        }
    }

    func testUnknownSizeIsNotRelabeledAsAWG() throws {
        let notice = try XCTUnwrap(ConduitFillAvailability.conductorNotice(size: "2000", insulation: .thhn))
        XCTAssertFalse(notice.contains("AWG"), notice)
        XCTAssertEqual(ConduitFillAvailability.sizeLabel("12"), "12 AWG")
        XCTAssertEqual(ConduitFillAvailability.sizeLabel("500"), "500 kcmil")
    }

    func testRestoredUnknownInsulationIsNotSilentlyTHHN() {
        XCTAssertEqual(ConduitFillAvailability.restoredInsulation("xhhw"), .xhhw)
        XCTAssertNil(ConduitFillAvailability.restoredInsulation("thwn-compact"))
        XCTAssertNil(ConduitFillAvailability.restoredInsulation(nil))
    }

    func testUnknownSavedInsulationStaysFlaggedUntilPicked() {
        let unknown = ConduitFillAvailability.Row(size: "12", insulationRaw: "thwn-compact")
        XCTAssertNil(unknown.insulation, "unknown raw value must not resolve to THHN")
        let notices = ConduitFillAvailability.notices(rows: [unknown], raceway: .emt, trade: "3/4")
        XCTAssertEqual(notices, [ConduitFillAvailability.unlistedInsulationNotice(raw: "thwn-compact")])
        XCTAssertTrue(notices[0].contains("thwn-compact"))
        XCTAssertTrue(notices[0].contains("will not substitute"))

        let picked = ConduitFillAvailability.Row(size: "12", insulationRaw: ConductorInsulationKind.xhhw.rawValue)
        XCTAssertEqual(picked.insulation, .xhhw)
        XCTAssertTrue(ConduitFillAvailability.notices(rows: [picked], raceway: .emt, trade: "3/4").isEmpty)
    }

    func testMissingSavedInsulationIsFlaggedNotTHHN() {
        let missing = ConduitFillAvailability.Row(size: "12", insulationRaw: "")
        XCTAssertNil(missing.insulation, "a saved row with no insulation must not resolve to THHN")
        let notices = ConduitFillAvailability.notices(rows: [missing], raceway: .emt, trade: "3/4")
        XCTAssertEqual(notices.count, 1)
        XCTAssertTrue(notices[0].contains("no insulation"), notices[0])
        XCTAssertTrue(notices[0].contains("will not assume THHN"), notices[0])
        XCTAssertEqual(ConduitFillAvailability.unresolvedInsulationLabel(raw: ""), "Not set — pick one")
        XCTAssertEqual(ConduitFillAvailability.unresolvedInsulationLabel(raw: "thwn-compact"), "Unlisted “thwn-compact” — pick one")
    }

    func testEGCNoteNamesTheInsulationAreaUsed() {
        let added = ConduitFillAvailability.egcNote(egcLabel: "6 AWG", egcSize: "6", insulation: .thhn, countEGC: true)
        XCTAssertTrue(added.counted)
        XCTAssertTrue(added.note.contains("THHN / THWN-2"))
        let off = ConduitFillAvailability.egcNote(egcLabel: "6 AWG", egcSize: "6", insulation: .thhn, countEGC: false)
        XCTAssertFalse(off.counted)
        XCTAssertEqual(off.note, "Recommended, not added")
        let missing = ConduitFillAvailability.egcNote(egcLabel: "2000 kcmil", egcSize: "2000", insulation: .xhhw, countEGC: true)
        XCTAssertFalse(missing.counted)
        XCTAssertTrue(missing.note.contains("not added"))
    }

    func testListedFillsAreNumericallyUnchanged() throws {
        // Four 12 AWG THHN in ¾ in EMT (the in-app example): 4 × 0.0133 / 0.533.
        let same = try ConduitFill.calculate(quantity: 4, size: "12", tradeSize: "3/4")
        XCTAssertEqual(same.totalWireArea, 0.0532, accuracy: 1e-9)
        XCTAssertEqual(same.actualFillPercent, 0.0532 / 0.533 * 100, accuracy: 1e-9)
        XCTAssertEqual(same.maxFillPercent, 40)
        XCTAssertTrue(same.passes)

        // Nipple ≤ 24 in stays 60 % (Table 1 Note 4).
        let nipple = try ConduitFill.calculate(
            groups: [ConduitFillGroup(quantity: 3, size: "3/0")], raceway: .emt, tradeSize: "1-1/2", nipple: true
        )
        XCTAssertEqual(nipple.maxFillPercent, 60)
        XCTAssertEqual(nipple.totalWireArea, 3 * 0.2679, accuracy: 1e-9)

        // Mixed sizes and insulations still sum their own Table 5 rows.
        let mixed = try ConduitFill.calculate(
            groups: [
                ConduitFillGroup(quantity: 3, size: "3/0", insulation: .thhn),
                ConduitFillGroup(quantity: 1, size: "6", insulation: .xhhw),
            ],
            raceway: .emt,
            tradeSize: "2"
        )
        XCTAssertEqual(mixed.totalWireArea, 3 * 0.2679 + 0.0590, accuracy: 1e-9)
        XCTAssertTrue(mixed.isMixed)
    }
}
