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

    // MARK: Control transformer fuses

    /// NEC 450.3(B): 167% and the 500% control-circuit allowance (430.72(C)(4)) are hard limits. Only the
    /// 125% band may go to the next standard size. A 10 A fuse on a 2 A primary is not protection.
    func testControlTransformerFusesStayUnderTheirLimit() throws {
        for (va, volts) in [(50.0, 480.0), (150, 480), (500, 480), (750, 480), (1000, 480), (1000, 240), (2000, 480), (4000, 480)] {
            let plan = try PanelControlTransformer.plan(va: va, primaryVolts: volts, secondaryVolts: 120)
            let device = try XCTUnwrap(plan.primaryDeviceAmps, "\(va) VA at \(volts) V")
            XCTAssertLessThanOrEqual(device, plan.primaryCeilingAmps, "\(va) VA at \(volts) V")
            XCTAssertGreaterThanOrEqual(device, plan.primaryFLA, "it has to carry full load: \(va) VA at \(volts) V")
            if plan.secondaryFLA < 9 {
                XCTAssertLessThanOrEqual(try XCTUnwrap(plan.secondaryDeviceAmps), plan.secondaryFLA * 1.67 + 1e-9)
            }
            XCTAssertGreaterThanOrEqual(try XCTUnwrap(plan.secondaryDeviceAmps), plan.secondaryFLA, "\(va) VA")
        }
        XCTAssertEqual(try PanelControlTransformer.plan(va: 500, primaryVolts: 480, secondaryVolts: 120).primaryDeviceAmps, 5)
        XCTAssertEqual(try PanelControlTransformer.plan(va: 1000, primaryVolts: 480, secondaryVolts: 120).primaryDeviceAmps, 3)
        // 5 kVA at 480 V is 10.4 A: 125% is 13.0 A and the next standard size, 15 A, is allowed.
        XCTAssertEqual(try PanelControlTransformer.plan(va: 5000, primaryVolts: 480, secondaryVolts: 120).primaryDeviceAmps, 15)
    }

    /// The bands start at 2 A and at 9 A, and round transformers land exactly on them.
    func testControlTransformerBandEdges() throws {
        XCTAssertEqual(try PanelControlTransformer.plan(va: 480, primaryVolts: 240, secondaryVolts: 120).primaryPercent, 167)
        XCTAssertEqual(try PanelControlTransformer.plan(va: 1080, primaryVolts: 120, secondaryVolts: 24).primaryPercent, 125)
    }

    /// A 1 kVA, 480 V unit is a stock item with a 3 A fuse, not “No standard rating fits”.
    func testSmallTransformerHasAFuse() throws {
        let small = try TransformerSizing.size(system: .singlePhase, load: .kVA(1), primaryVolts: 480, secondaryVolts: 120, continuous: false)
        XCTAssertEqual(small.primaryOnly.deviceAmps, 3)
        XCTAssertEqual(small.primaryWithSecondary.deviceAmps, 5)
        XCTAssertEqual(small.secondaryProtection.deviceAmps, 12)
        let large = try TransformerSizing.size(system: .threePhase, load: .kVA(75), primaryVolts: 480, secondaryVolts: 208, continuous: false)
        XCTAssertEqual(large.primaryOnly.deviceAmps, 125)
        XCTAssertEqual(large.primaryWithSecondary.deviceAmps, 225)
    }

    /// An electron in 1 V/m feels 1.6e-19 N, which moves it a great deal.
    func testATinyForceIsNotNoForce() throws {
        let still = FieldVector(x: 0, y: 0, z: 0)
        let electron = try EMFields.lorentz(charge: -1.602e-19, electric: FieldVector(x: 1, y: 0, z: 0), velocity: still, magnetic: still)
        XCTAssertFalse(electron.note.contains("about zero"), electron.note)
        // A velocity selector: E and v × B cancel, which really is no force.
        let selector = try EMFields.lorentz(charge: -1.602e-19, electric: FieldVector(x: 0, y: 1000, z: 0),
                                            velocity: FieldVector(x: 1e5, y: 0, z: 0), magnetic: FieldVector(x: 0, y: 0, z: 0.01))
        XCTAssertTrue(selector.note.contains("about zero"), selector.note)
    }

    // MARK: Big feeders in cable tray

    private func tray(type: CableLadderTrayType = .ladder, _ cables: [CableLadderCableInput]) throws -> CableLadderResult {
        try CableLadder.calculate(CableLadderInput(trayType: type, contents: .multiconductorMixed, widthInches: 12, depthInches: 4, cables: cables))
    }

    /// NEC 392.22(A)(1)(a): multiconductor cables 4/0 and larger go in one layer, and their diameters
    /// may add up to the tray width. Three 3-inch feeders in a 12-inch tray are legal. By area they looked 51% over.
    func testLargeMulticonductorCablesAreJudgedByWidth() throws {
        let feeder = CableLadderCableInput.Sizing.overallDiameter(inches: 3, weightLbPerKft: nil)
        let legal = try tray([CableLadderCableInput(count: 3, sizing: feeder, conductors4OughtOrLarger: true)])
        XCTAssertNotEqual(legal.status, .fail, "\(legal.reasons)")
        XCTAssertEqual(legal.codePercent, 75, accuracy: 1e-9)
        XCTAssertTrue(legal.basis.contains("392.22(A)(1)(a)"), legal.basis)
        XCTAssertEqual(try tray([CableLadderCableInput(count: 5, sizing: feeder, conductors4OughtOrLarger: true)]).status, .fail)
        // Solid bottom: 90% of the width, 392.22(A)(3)(a).
        let solid = try tray(type: .solidBottom, [CableLadderCableInput(count: 3, sizing: feeder, conductors4OughtOrLarger: true)])
        XCTAssertEqual(solid.codePercent, 9 / 10.8 * 100, accuracy: 1e-9)
    }

    /// 392.22(A)(1)(c): the small ones get Table 392.22(A) Column 2, 14 − 1.2 Sd in a 12-inch tray.
    func testMixedLargeAndSmallMulticonductorCables() throws {
        let mixed = try tray([
            CableLadderCableInput(count: 2, sizing: .overallDiameter(inches: 3, weightLbPerKft: nil), conductors4OughtOrLarger: true),
            CableLadderCableInput(count: 4, sizing: .overallDiameter(inches: 1, weightLbPerKft: nil)),
        ])
        XCTAssertEqual(try XCTUnwrap(mixed.allowableArea), 14 - 1.2 * 6, accuracy: 1e-9)
        XCTAssertEqual(mixed.codePercent, max(4 * .pi / 4 / 6.8, 0.5) * 100, accuracy: 1e-6)
        XCTAssertTrue(mixed.basis.contains("392.22(A)(1)(c)"), mixed.basis)
        // Nothing changes for cables under 4/0, and the note says where the other rule is.
        let small = try tray([CableLadderCableInput(count: 4, sizing: .overallDiameter(inches: 1, weightLbPerKft: nil))])
        XCTAssertEqual(small.codePercent, .pi / 14 * 100, accuracy: 1e-9)
        XCTAssertTrue(small.notes.contains { $0.contains("4/0") }, "\(small.notes)")
    }

    // MARK: Receptacle faces

    private func pins(_ code: String) throws -> [FacePin] {
        try XCTUnwrap(ReceptacleSelector.allConfigs.first { $0.code == code }, code).face.pins
    }

    /// Someone holds the phone up to the wall. Drawn with the ground down, as most are installed.
    func testStraightBladeFacesMatchTheReceptacle() throws {
        // 6-50R: two vertical slots. It was drawn, and captioned, as a 6-15R.
        XCTAssertEqual(try pins("6-50R").filter { $0.kind != .ground }.map(\.shape), [.slotVertical, .slotVertical])
        XCTAssertEqual(try pins("6-30R").filter { $0.kind != .ground }.map(\.shape), [.slotHorizontal, .slotHorizontal])
        // The 30 A neutrals are L-shaped so a 50 A plug cannot go in.
        XCTAssertEqual(try pins("5-30R").first { $0.kind == .neutral }?.shape, .slotL)
        XCTAssertEqual(try pins("5-50R").first { $0.kind == .neutral }?.shape, .slotVertical)
        XCTAssertEqual(try pins("14-30R").first { $0.kind == .neutral }?.shape, .slotL)
        XCTAssertEqual(try pins("14-50R").first { $0.kind == .neutral }?.shape, .slotVertical)
        for code in ["14-20R", "14-30R", "14-50R", "14-60R"] {
            let face = try pins(code)
            let hots = face.filter { $0.kind == .line1 || $0.kind == .line2 }
            XCTAssertEqual(hots.map(\.shape), [.slotVertical, .slotVertical], code)
            let neutral = try XCTUnwrap(face.first { $0.kind == .neutral })
            let ground = try XCTUnwrap(face.first { $0.kind == .ground })
            XCTAssertEqual(neutral.x, 0, accuracy: 0.01, "\(code): the neutral is straight across from the ground")
            XCTAssertGreaterThan(neutral.y, 0, code)
            XCTAssertLessThan(ground.y, 0, code)
        }
        XCTAssertEqual(try pins("15-60R").filter { $0.shape == .slotVertical }.count, 1)
        XCTAssertEqual(try pins("15-60R").filter { $0.shape == .slotHorizontal }.count, 2)
    }

    /// The words under the drawing, which VoiceOver reads, name the device on screen.
    func testEveryStraightBladeCaptionNamesItsOwnDevice() {
        for config in ReceptacleSelector.allConfigs where config.family == .nemaStraight {
            XCTAssertTrue(config.face.caption.contains(config.code), "\(config.code): \(config.face.caption)")
        }
    }

    /// NEC 406.9: a 15 or 20 A receptacle in a damp or wet place is a weather-resistant NEMA one with a cover.
    /// The tool answered a kitchen or a patio with an industrial pin-and-sleeve connector.
    func testDampAndWetPlacesGetAWeatherResistantReceptacle() throws {
        for place in [ReceptacleEnvironment.damp, .wetOutdoor] {
            let patio = try ReceptacleSelector.select(ReceptacleQuery(volts: 120, phase: .singlePhase2Wire, amps: 20, environment: place))
            XCTAssertEqual(patio[0].config.code, "5-20R", "\(place)")
            XCTAssertTrue(patio[0].reasons.contains { $0.contains("406.9") }, "\(patio[0].reasons)")
            XCTAssertTrue(patio[0].caveats.contains { $0.contains("GFCI") })
            // Above 20 A nothing changes.
            let large = try ReceptacleSelector.select(ReceptacleQuery(volts: 480, phase: .threePhase, amps: 60, environment: place))
            XCTAssertNotEqual(large[0].config.family, .nemaStraight)
        }
    }

    func testTheRVReceptacleIsListed() throws {
        let rv = try ReceptacleSelector.select(ReceptacleQuery(volts: 120, phase: .singlePhase2Wire, amps: 30, family: .straight))
        let tt = try XCTUnwrap(rv.first { $0.config.code == "TT-30R" })
        XCTAssertEqual(tt.config.amps, 30)
        XCTAssertTrue(tt.config.hasNeutral)
        XCTAssertTrue(tt.caveats.contains { $0.contains("120 V only") }, "\(tt.caveats)")
    }

    /// Contact names clockwise from the earth, looking at the front.
    private func clockwise(_ face: FaceDiagram) throws -> [ContactKind] {
        func angle(_ pin: FacePin) -> Double { atan2(pin.x, pin.y) }
        let earth = try XCTUnwrap(face.pins.first { $0.kind == .ground })
        let others = face.pins.filter { $0.kind != .ground }
        return others.sorted {
            let first = (angle($0) - angle(earth) + 4 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
            let second = (angle($1) - angle(earth) + 4 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
            return first < second
        }.map(\.kind)
    }

    /// AS/NZS 3112 and 3000: earth, active, neutral clockwise from the front. BS 1363 and BS 546 are the same.
    /// The Australian and the big round-pin outlets had live and neutral swapped.
    func testLiveIsOnTheRightSideOfPolarizedOutlets() throws {
        XCTAssertEqual(try clockwise(ReceptacleFaces.householdTypeI()), [.line1, .neutral])
        XCTAssertEqual(try clockwise(ReceptacleFaces.householdBS1363()), [.line1, .neutral])
        XCTAssertEqual(try clockwise(ReceptacleFaces.householdTypeM()), [.line1, .neutral])
        // IEC 60309-2, and the same order for the larger pin-and-sleeve drawing.
        XCTAssertEqual(try clockwise(ReceptacleFaces.iec(poles: .threePlusNE, hour: 6)), [.line1, .line2, .line3, .neutral])
        XCTAssertEqual(try clockwise(ReceptacleFaces.pinSleeve(hasNeutral: true, hots: 3, caption: "")), [.line1, .line2, .line3, .neutral])
        XCTAssertEqual(try clockwise(ReceptacleFaces.pinSleeve(hasNeutral: false, hots: 3, caption: "")), [.line1, .line2, .line3])
    }

    /// L14: the neutral is straight across from the hooked ground. L21, L22 and L23: the ground is the center pin.
    /// L5 and L7 follow every 125 V receptacle: ground, neutral, hot clockwise.
    func testTwistLockContactsAreWhereTheyAre() throws {
        let l14 = try pins("L14-30R")
        let ground = try XCTUnwrap(l14.first { $0.kind == .ground })
        let neutral = try XCTUnwrap(l14.first { $0.kind == .neutral })
        XCTAssertEqual(neutral.x, -ground.x, accuracy: 0.05)
        XCTAssertEqual(neutral.y, -ground.y, accuracy: 0.05)
        for code in ["L21-30R", "L22-30R", "L23-20R"] {
            let center = try XCTUnwrap(try pins(code).first { $0.kind == .ground })
            XCTAssertEqual(center.x, 0, accuracy: 0.01, code)
            XCTAssertEqual(center.y, 0, accuracy: 0.01, code)
        }
        XCTAssertEqual(try clockwise(ReceptacleFaces.locking(wires: 3, hasNeutral: true, hasThirdHot: false)), [.neutral, .line1])
        XCTAssertEqual(try clockwise(ReceptacleFaces.locking(wires: 4, hasNeutral: false, hasThirdHot: true)), [.line1, .line2, .line3])
    }

    /// An outlet with no fixed live side must not look as if it has one.
    func testUnpolarizedOutletsSaySo() {
        for face in [ReceptacleFaces.householdTypeC(), ReceptacleFaces.householdSchuko(), ReceptacleFaces.householdTypeL()] {
            XCTAssertTrue(face.caption.contains("either hole can be live"), face.caption)
        }
        for face in [ReceptacleFaces.householdTypeE(), ReceptacleFaces.householdTypeJ(), ReceptacleFaces.householdTypeK()] {
            XCTAssertTrue(face.caption.contains("Test which hole is live"), face.caption)
        }
    }

    /// 480 V between two hots has no neutral, and twist-lock contacts are curved blades, not round pins.
    func testIndustrialFacesNameWhatIsThere() throws {
        let twoHots = try XCTUnwrap(ReceptacleSelector.allConfigs.first { $0.code == "IEC 60309 2P+E 30A 7h" })
        XCTAssertFalse(twoHots.face.pins.contains { $0.kind == .neutral })
        for config in ReceptacleSelector.allConfigs where config.family == .nemaLocking {
            XCTAssertTrue(config.face.caption.contains(config.code), config.face.caption)
            XCTAssertTrue(config.face.caption.contains("curved"), config.face.caption)
        }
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
