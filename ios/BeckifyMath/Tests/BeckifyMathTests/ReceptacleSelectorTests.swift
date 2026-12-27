import XCTest
@testable import BeckifyMath

final class ReceptacleSelectorTests: XCTestCase {
    func test120VSinglePhase15AIndoorIs515RFamily() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 120,
                phase: .singlePhase2Wire,
                amps: 15,
                environment: .indoorDry,
                family: .any
            )
        )
        XCTAssertFalse(matches.isEmpty)
        XCTAssertEqual(matches[0].config.code, "5-15R")
        XCTAssertEqual(matches[0].config.family, .nemaStraight)
        XCTAssertEqual(matches[0].config.poles, 2)
        XCTAssertEqual(matches[0].config.wires, 3)
        XCTAssertTrue(matches[0].config.hasNeutral)
        XCTAssertTrue(matches[0].catalog.contains { $0.partNumber == "HBL5262" })
        XCTAssertTrue(matches[0].catalog.contains { $0.maker == "Leviton" && $0.partNumber == "5262" })
        XCTAssertTrue(matches[0].catalog.contains { $0.maker.contains("Pass") && $0.partNumber == "5262" })
        XCTAssertTrue(matches.contains { $0.config.code == "L5-15R" })
    }

    func test480VThreePhase30ALockingIsL16_30() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 480,
                phase: .threePhase,
                amps: 30,
                environment: .indoorDry,
                family: .locking,
                neutral: .none
            )
        )
        XCTAssertEqual(matches[0].config.code, "L16-30R")
        XCTAssertEqual(matches[0].config.family, .nemaLocking)
        XCTAssertFalse(matches[0].config.hasNeutral)
        XCTAssertEqual(matches[0].config.amps, 30)
        XCTAssertTrue(matches[0].catalog.contains { $0.partNumber == "HBL2730" })
        XCTAssertFalse(matches.contains { $0.config.family == .iec60309 })
    }

    func test480VThreePhase30AIECIs3PPlusE7h() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 480,
                phase: .threePhase,
                amps: 30,
                environment: .indoorDry,
                family: .iecPinSleeve,
                neutral: .none
            )
        )
        let top = matches[0]
        XCTAssertEqual(top.config.family, .iec60309)
        XCTAssertEqual(top.config.iecPolesLabel, "3P+E")
        XCTAssertEqual(top.config.iecEarthHour, 7)
        XCTAssertFalse(top.config.hasNeutral)
        XCTAssertTrue(top.catalog.contains { $0.partNumber == "HBL430R7W" })
        XCTAssertFalse(matches.contains { $0.config.iecEarthHour == 6 && $0.config.iecPolesLabel == "3P+E" })
    }

    func testIECClockPositions() {
        XCTAssertEqual(IEC60309.earthHour(volts: 120, poles: .twoPlusE, frequencyHz: 60), 4)
        XCTAssertEqual(IEC60309.earthHour(volts: 230, poles: .twoPlusE, frequencyHz: 50), 6)
        XCTAssertEqual(IEC60309.earthHour(volts: 277, poles: .twoPlusE, frequencyHz: 60), 5)
        XCTAssertNil(IEC60309.earthHour(volts: 277, poles: .twoPlusE, frequencyHz: 50))
        XCTAssertEqual(IEC60309.earthHour(volts: 208, poles: .threePlusE, frequencyHz: 60), 9)
        XCTAssertEqual(IEC60309.earthHour(volts: 400, poles: .threePlusE, frequencyHz: 50), 6)
        XCTAssertEqual(IEC60309.earthHour(volts: 480, poles: .threePlusE, frequencyHz: 60), 7)
        XCTAssertEqual(IEC60309.earthHour(volts: 208, poles: .threePlusNE, frequencyHz: 60), 9)
        XCTAssertEqual(IEC60309.earthHour(volts: 480, poles: .threePlusNE, frequencyHz: 60), 7)
    }

    func test20ALoadDoesNotSelect15ADevice() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(volts: 120, phase: .singlePhase2Wire, amps: 20, family: .straight)
        )
        XCTAssertEqual(matches[0].config.code, "5-20R")
        XCTAssertFalse(matches.contains { $0.config.code == "5-15R" })
    }

    func testIsolatedGroundUsesCitedIGPart() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 120,
                phase: .singlePhase2Wire,
                amps: 15,
                family: .straight,
                isolatedGround: true
            )
        )
        XCTAssertTrue(matches[0].catalog.contains { $0.partNumber == "IG5262" })
    }

    func testHazardousIsFlaggedNotClassifiedStamp() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 120,
                phase: .singlePhase2Wire,
                amps: 15,
                environment: .hazardous,
                family: .straight
            )
        )
        XCTAssertTrue(matches[0].caveats.contains { $0.localizedCaseInsensitiveContains("classified-area") })
        XCTAssertTrue(matches[0].caveats.contains { $0.localizedCaseInsensitiveContains("not a classified") })
    }

    func testMeltric480V30AHasPublicPN() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 480,
                phase: .threePhase,
                amps: 30,
                family: .switchedDisconnect,
                neutral: .none
            )
        )
        XCTAssertTrue(matches.contains { $0.config.code.contains("DS30 3P+G") })
        XCTAssertTrue(matches.contains { $0.catalog.contains { $0.partNumber == "33-34043" } })
        XCTAssertTrue(matches.contains { $0.catalog.contains { $0.partNumber == "63-34043" } })
    }

    func testNoInventedSKUWhenCatalogMissing() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 600,
                phase: .singlePhase2Wire,
                amps: 20,
                family: .locking
            )
        )
        XCTAssertEqual(matches[0].config.code, "L9-20R")
        XCTAssertTrue(matches[0].catalog.isEmpty)
        XCTAssertEqual(
            matches[0].catalogFallback,
            "Confirm current catalog — no public part number is cited for this configuration."
        )
    }

    func testRejectsZeroVoltage() {
        XCTAssertThrowsError(
            try ReceptacleSelector.select(
                ReceptacleQuery(volts: 0, phase: .singlePhase2Wire, amps: 15)
            )
        )
    }

    func testFractionalLoadKeepsDecimalInReasons() throws {
        XCTAssertEqual(FormatAmps.amps(15), "15A")
        XCTAssertEqual(FormatAmps.amps(12.5), "12.5A")
        XCTAssertNotEqual(FormatAmps.amps(12.5), "13A")
        XCTAssertNotEqual(FormatAmps.amps(12.5), "12A")
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(volts: 120, phase: .singlePhase2Wire, amps: 12.5, family: .straight)
        )
        XCTAssertEqual(matches[0].config.code, "5-15R")
        XCTAssertTrue(matches[0].reasons.contains { $0.contains("12.5A") })
        XCTAssertFalse(matches[0].reasons.contains { $0.contains("13A") })
    }

    func testCurrentAboveTableLimitUsesMatchingGuard() {
        XCTAssertThrowsError(
            try ReceptacleSelector.select(
                ReceptacleQuery(volts: 120, phase: .singlePhase2Wire, amps: 450)
            )
        ) { error in
            XCTAssertEqual(
                error as? CalcError,
                .outOfRange("This selector’s tables stop at 400 A. Confirm current catalog above that.")
            )
        }
        XCTAssertNoThrow(
            try ReceptacleSelector.select(
                ReceptacleQuery(
                    volts: 120,
                    phase: .singlePhase2Wire,
                    amps: 125,
                    family: .iecPinSleeve
                )
            )
        )
        XCTAssertNoThrow(
            try ReceptacleSelector.select(
                ReceptacleQuery(
                    volts: 480,
                    phase: .threePhase,
                    amps: 400,
                    family: .switchedDisconnect,
                    neutral: .none
                )
            )
        )
    }

    func testAmpPresetsAndStandardAmpsReach400() {
        XCTAssertEqual(ReceptacleSelector.standardAmps.last, 400)
        XCTAssertTrue(ReceptacleSelector.standardAmps.contains(150))
        XCTAssertTrue(ReceptacleSelector.standardAmps.contains(200))
        XCTAssertTrue(ReceptacleSelector.standardAmps.contains(315))
        XCTAssertEqual(ReceptacleAmpPreset.a400.amps, 400)
        XCTAssertEqual(ReceptacleAmpPreset.a13.amps, 13)
        XCTAssertEqual(ReceptacleVoltagePreset.v230.volts, 230)
        XCTAssertEqual(ReceptacleVoltagePreset.v400.volts, 400)
    }

    func testCatalogIDsAreUnique() {
        let ids = ReceptacleSelector.allConfigs.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
    }

    func test480VThreePhase200APrefersMeltricDecontactor() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 480,
                phase: .threePhase,
                amps: 200,
                family: .switchedDisconnect,
                neutral: .none
            )
        )
        XCTAssertTrue(matches.contains { $0.config.code.contains("DS200 3P+G") && $0.config.amps == 200 })
        XCTAssertTrue(matches.contains { $0.catalog.contains { $0.partNumber == "37-24043" } })
        XCTAssertEqual(matches[0].config.family, .switchedDisconnect)
        XCTAssertGreaterThanOrEqual(matches[0].config.amps, 200)
    }

    func test480VThreePhase400AMatchesMeltricDR400() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 480,
                phase: .threePhase,
                amps: 400,
                family: .switchedDisconnect,
                neutral: .none
            )
        )
        XCTAssertTrue(matches.contains { $0.config.code.contains("DR400 3P+G") })
        XCTAssertTrue(matches.contains { $0.catalog.contains { $0.partNumber == "39-44043-172" } })
        XCTAssertTrue(matches[0].caveats.contains { $0.localizedCaseInsensitiveContains("not a switch-rated") })
    }

    func test480VThreePhase200AAnyFamilyReturnsMeltricOrIEC() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 480,
                phase: .threePhase,
                amps: 200,
                family: .any,
                neutral: .none
            )
        )
        XCTAssertTrue(matches.contains { $0.config.family == .switchedDisconnect })
        XCTAssertTrue(matches.contains { $0.config.family == .iec60309 && $0.config.amps >= 200 })
        XCTAssertEqual(matches[0].config.family, .switchedDisconnect)
    }

    func test230V16AHouseholdIncludesSchuko() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 230,
                phase: .singlePhase2Wire,
                amps: 16,
                environment: .indoorDry,
                family: .household,
                frequencyHz: 50
            )
        )
        XCTAssertFalse(matches.isEmpty)
        XCTAssertEqual(matches[0].config.family, .internationalHousehold)
        XCTAssertTrue(matches.contains { $0.config.code.localizedCaseInsensitiveContains("Schuko") })
        XCTAssertTrue(matches.contains { $0.config.code.contains("Type E") })
        XCTAssertFalse(matches.contains { $0.config.code.contains("BS 1363") })
        XCTAssertTrue(matches[0].catalog.isEmpty)
        XCTAssertEqual(
            matches[0].catalogFallback,
            "Confirm current catalog — no public part number is cited for this configuration."
        )
    }

    func test230V13ABS1363Household() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 230,
                phase: .singlePhase2Wire,
                amps: 13,
                family: .household,
                frequencyHz: 50
            )
        )
        XCTAssertTrue(matches.contains { $0.config.code.contains("BS 1363") })
        XCTAssertGreaterThanOrEqual(matches[0].config.amps, 13)
    }

    func testMeltricCitedPNsUseSeriesCatalogURLs() {
        let ds60 = ReceptacleSelector.allConfigs.first { $0.id == "meltric-ds60-3P+G-480" }
        XCTAssertEqual(ds60?.catalog.first?.partNumber, "33-64043")
        XCTAssertTrue(ds60?.catalog.first?.sourceURL.contains("meltric-catalog-ds60-en.pdf") == true)
        let dsn150 = ReceptacleSelector.allConfigs.first { $0.id == "meltric-dsn150-3P+G-480" }
        XCTAssertEqual(dsn150?.catalog.first?.partNumber, "63-94043")
        XCTAssertTrue(dsn150?.catalog.first?.sourceURL.contains("meltric-catalog-dsn150-en.pdf") == true)
    }

    func testIECFacePutsEarthOnRequestedHour() {
        let face = ReceptacleFaces.iec(poles: .threePlusE, hour: 7)
        XCTAssertEqual(face.earthHour, 7)
        XCTAssertTrue(face.keywayAtSix)
        let earth = face.pins.first { $0.kind == .ground }
        XCTAssertEqual(earth?.clockAngle, 210)
    }

    func testFaceOutlineFollowsFamily() throws {
        XCTAssertEqual(ReceptacleFaces.nema5_15().outline, .rectangular)
        XCTAssertEqual(ReceptacleFaces.nema6_20().outline, .rectangular)
        XCTAssertEqual(ReceptacleFaces.nema14(amps: 30).outline, .rectangular)
        XCTAssertEqual(ReceptacleFaces.nema15(amps: 30).outline, .rectangular)
        XCTAssertEqual(ReceptacleFaces.locking(wires: 3, hasNeutral: true, hasThirdHot: false).outline, .round)
        XCTAssertEqual(ReceptacleFaces.iec(poles: .twoPlusE, hour: 4).outline, .round)
        XCTAssertEqual(ReceptacleFaces.meltric(hasNeutral: false, hots: 3).outline, .round)
        XCTAssertEqual(ReceptacleFaces.householdBS1363().outline, .rectangular)
        XCTAssertEqual(ReceptacleFaces.householdTypeI().outline, .rectangular)
        XCTAssertEqual(ReceptacleFaces.householdTypeC().outline, .round)
        XCTAssertEqual(ReceptacleFaces.householdSchuko().outline, .round)
        XCTAssertEqual(ReceptacleFaces.householdTypeE().outline, .round)
        XCTAssertEqual(ReceptacleFaces.householdTypeJ().outline, .round)
        XCTAssertEqual(ReceptacleFaces.householdTypeK().outline, .round)
        XCTAssertEqual(ReceptacleFaces.householdTypeL().outline, .round)
        XCTAssertEqual(ReceptacleFaces.householdTypeM().outline, .round)

        let straight = try ReceptacleSelector.select(
            ReceptacleQuery(volts: 120, phase: .singlePhase2Wire, amps: 15, family: .straight)
        )
        let locking = try ReceptacleSelector.select(
            ReceptacleQuery(volts: 120, phase: .singlePhase2Wire, amps: 15, family: .locking)
        )
        XCTAssertEqual(straight[0].config.face.outline, .rectangular)
        XCTAssertEqual(locking[0].config.face.outline, .round)
        XCTAssertEqual(straight[0].config.face.caption, ReceptacleFaces.nema5_15().caption)
        XCTAssertNotEqual(straight[0].config.face.caption, locking[0].config.face.caption)
    }

    func testFaceVoiceOverLeadsWithIdentityAndKeepsCaption() throws {
        let matches = try ReceptacleSelector.select(
            ReceptacleQuery(volts: 120, phase: .singlePhase2Wire, amps: 15, family: .straight)
        )
        let config = matches[0].config
        let spoken = config.faceVoiceOver
        XCTAssertTrue(spoken.hasPrefix("5-15R, 15 A, 125 V, 2P3W. "))
        XCTAssertTrue(spoken.hasSuffix(config.face.caption))
        let captionAt = try XCTUnwrap(spoken.range(of: config.face.caption)?.lowerBound)
        let ampsAt = try XCTUnwrap(spoken.range(of: "15 A")?.lowerBound)
        XCTAssertLessThan(ampsAt, captionAt)

        let iec = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 480,
                phase: .threePhase,
                amps: 30,
                family: .iecPinSleeve,
                neutral: .none
            )
        )
        let iecSpoken = iec[0].config.faceVoiceOver
        XCTAssertTrue(iecSpoken.hasPrefix(iec[0].config.code))
        XCTAssertTrue(iecSpoken.contains("7 h earth"))
        XCTAssertTrue(iecSpoken.hasSuffix(iec[0].config.face.caption))
        XCTAssertEqual(iec[0].config.face.outline, .round)
    }

    func testIsolatedGroundAndGFCIStayCalloutsOnTheSameFace() throws {
        let plain = try ReceptacleSelector.select(
            ReceptacleQuery(volts: 120, phase: .singlePhase2Wire, amps: 15, family: .straight)
        )
        let calledOut = try ReceptacleSelector.select(
            ReceptacleQuery(
                volts: 120,
                phase: .singlePhase2Wire,
                amps: 15,
                family: .straight,
                isolatedGround: true,
                preferGFCI: true
            )
        )
        XCTAssertEqual(plain[0].config.id, calledOut[0].config.id)
        XCTAssertEqual(plain[0].config.face, calledOut[0].config.face)
        XCTAssertEqual(plain[0].config.face.caption, calledOut[0].config.face.caption)
        XCTAssertEqual(plain[0].config.face.outline, calledOut[0].config.face.outline)
        XCTAssertEqual(plain[0].config.faceVoiceOver, calledOut[0].config.faceVoiceOver)
        XCTAssertTrue(calledOut[0].catalog.contains { $0.partNumber == "IG5262" })
        XCTAssertTrue(calledOut[0].caveats.contains { $0.localizedCaseInsensitiveContains("GFCI") })
    }
}
