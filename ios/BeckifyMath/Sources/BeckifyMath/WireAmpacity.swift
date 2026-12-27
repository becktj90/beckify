import Foundation

public struct AmpacityDeratingInput: Equatable, Sendable {
    public var size: String
    public var material: ConductorMaterial
    public var insulation: ConductorTempColumn
    public var termination: ConductorTempColumn
    public var ambientC: Double
    public var currentCarryingCount: Int
    public var parallelRuns: Int
    public var continuousLoad: Bool
    public var loadAmps: Double?
    public var ocpdAmps: Double?

    public init(
        size: String,
        material: ConductorMaterial,
        insulation: ConductorTempColumn = .c90,
        termination: ConductorTempColumn = .c75,
        ambientC: Double = 30,
        currentCarryingCount: Int = 3,
        parallelRuns: Int = 1,
        continuousLoad: Bool = false,
        loadAmps: Double? = nil,
        ocpdAmps: Double? = nil
    ) {
        self.size = size
        self.material = material
        self.insulation = insulation
        self.termination = termination
        self.ambientC = ambientC
        self.currentCarryingCount = currentCarryingCount
        self.parallelRuns = parallelRuns
        self.continuousLoad = continuousLoad
        self.loadAmps = loadAmps
        self.ocpdAmps = ocpdAmps
    }
}

public struct AmpacityDeratingResult: Equatable, Sendable {
    public var size: String
    public var label: String
    public var material: ConductorMaterial
    public var insulation: ConductorTempColumn
    public var termination: ConductorTempColumn
    public var ambientC: Double
    public var currentCarryingCount: Int
    public var parallelRuns: Int
    public var continuousLoad: Bool

    public var baseAmpacity: Double
    public var ambientFactor: Double
    public var cccFactor: Double
    public var correctedAmpacity: Double
    public var terminationCap: Double
    public var usablePerRun: Double
    public var usableTotal: Double
    public var limitedByTermination: Bool

    public var loadAmps: Double?
    /// The load, or 125 % of a continuous load. Checked at the terminals before derating, and sets the device.
    public var requiredAmpacity: Double?
    /// The load itself. The usable (derated) ampacity has to reach this: NEC 210.19(A)(1) and 215.2(A)(1)
    /// never apply the 125 % and the derating factors together.
    public var requiredUsableAmps: Double?
    public var passesLoad: Bool?
    public var marginAmps: Double?

    public var recommendedOCPD: Int?
    /// When true, `recommendedOCPD` may use 240.4(B) next-size-up above usable ampacity.
    public var nextSizeUpAllowed: Bool
    public var ocpdGuidanceNote: String?
    public var ocpdOK: Bool?
    public var nextLargerSize: String?
    /// False when parallel runs were requested for a size below 1/0 AWG (310.10(G)).
    public var parallelEligible: Bool

    public var trace: [CalculationTraceStep]
    public var warnings: [DesignWarning]
    public var citations: [CodeCitation]
    public var formula: String

    public var seedForVoltageDrop: ConductorDesignSeed {
        ConductorDesignSeed(
            sourceToolID: "wireAmpacity",
            sourceSummary: "\(label) \(material.displayName), usable \(FormatTrace.amps(usableTotal))",
            loadAmps: loadAmps ?? usableTotal,
            material: material,
            size: size,
            parallelRuns: parallelRuns,
            insulationCelsius: insulation.rawValue,
            terminationCelsius: termination.rawValue
        )
    }
}

public struct ConductorSelectionResult: Equatable, Sendable {
    public var loadAmps: Double
    public var requiredAmpacity: Double
    public var continuousLoad: Bool
    public var material: ConductorMaterial
    public var insulation: ConductorTempColumn
    public var termination: ConductorTempColumn
    public var ambientC: Double
    public var currentCarryingCount: Int
    public var parallelRuns: Int
    public var selected: AmpacityDeratingResult
    public var nextLarger: AmpacityDeratingResult?
    public var formula: String
}

/// NEC Table 310.16 ampacity with ambient correction, CCC adjustment, and
/// termination capping — calculation order is explicit in the result trace.
public enum WireAmpacity {
    public static var table310_16_75C: [AmpacityRow] {
        NECTables.wireSizeOrder.map { size in
            AmpacityRow(
                size: size,
                label: NECTables.wireLabel(size),
                copper75C: NECTables.ampacity75C(size: size, material: .copper),
                aluminum75C: NECTables.ampacity75C(size: size, material: .aluminum)
            )
        }
    }

    /// Termination column to assume when the caller has not chosen one, per NEC 110.14(C)(1).
    ///
    /// Loads of 100 A or less use the 60 °C column ((C)(1)(a)) unless the equipment is listed and marked
    /// for 75 °C. Over 100 A uses the 75 °C column ((C)(1)(b)). Motors with Design B, C, or D may use
    /// 75 °C conductors ((C)(1)(a)(4)); motor paths choose `.c75` themselves rather than calling this.
    public static func defaultTermination(loadAmps: Double, equipmentMarked75C: Bool = false) -> ConductorTempColumn {
        if equipmentMarked75C { return .c75 }
        // Tolerance so a computed 100 A is not pushed over by floating-point noise.
        return loadAmps <= 100 + 1e-9 ? .c60 : .c75
    }

    /// Compatibility wrapper: 75 °C column, ≤3 CCC, 30 °C ambient, noncontinuous.
    ///
    /// Stays at 75 °C regardless of load: its production caller is the motor path (`MotorNameplate`,
    /// 110.14(C)(1)(a)(4), Design B, C, or D). For other loads, call `selectConductor` with
    /// `defaultTermination(loadAmps:equipmentMarked75C:)`.
    public static func smallestConductor(loadAmps: Double, material: ConductorMaterial) throws -> WireSizeResult {
        let pick = try selectConductor(
            loadAmps: loadAmps,
            material: material,
            insulation: .c75,
            termination: .c75,
            ambientC: 30,
            currentCarryingCount: 3,
            parallelRuns: 1,
            continuousLoad: false
        )
        return WireSizeResult(
            loadAmps: pick.loadAmps,
            material: material,
            size: pick.selected.size,
            label: pick.selected.label,
            ampacity: Int(pick.selected.usablePerRun.rounded(.towardZero)),
            formula: pick.formula
        )
    }

    public static func evaluate(_ input: AmpacityDeratingInput) throws -> AmpacityDeratingResult {
        // Reject ≤0 and fractional counts. Do not clamp bad parallel input to 1.
        let runs = try WholeCount.parse(Double(input.parallelRuns), name: "Parallel runs")
        let ccc = try WholeCount.parse(Double(input.currentCarryingCount), name: "Current-carrying conductor count")
        guard input.ambientC.isFinite else {
            throw CalcError.missing("ambient temperature")
        }
        try NECAmpacityFactors.requireAmbientInDomain(ambientC: input.ambientC, insulation: input.insulation)
        guard input.termination.rawValue <= input.insulation.rawValue else {
            throw CalcError.outOfRange(
                "Termination rating (\(input.termination.displayName)) cannot exceed insulation rating (\(input.insulation.displayName))."
            )
        }

        let parallelEligible = isParallelEligible(size: input.size)
        if runs > 1, !parallelEligible {
            throw CalcError.outOfRange(
                "NEC 310.10(G) generally permits paralleling only for 1/0 AWG and larger. \(NECTables.wireLabel(input.size)) is not eligible for parallel runs in this tool."
            )
        }

        guard let base = NECAmpacityFactors.ampacity(size: input.size, material: input.material, column: input.insulation).map(Double.init) else {
            throw CalcError.notListed("No Table 310.16 listing for \(NECTables.wireLabel(input.size)) \(input.material.displayName) at \(input.insulation.displayName).")
        }
        guard let termCap = NECAmpacityFactors.ampacity(size: input.size, material: input.material, column: input.termination).map(Double.init) else {
            throw CalcError.notListed("No Table 310.16 termination column for \(NECTables.wireLabel(input.size)) \(input.material.displayName) at \(input.termination.displayName).")
        }

        let ambient = NECAmpacityFactors.ambientCorrectionFactor(ambientC: input.ambientC, insulation: input.insulation)
        if ambient <= 0 {
            throw CalcError.outOfRange(
                "Ambient \(FormatTrace.number(input.ambientC, digits: 0)) °C exceeds the usable range for \(input.insulation.displayName) insulation (Table 310.15(B)(1)(1))."
            )
        }
        let bundle = try NECAmpacityFactors.cccAdjustmentFactor(currentCarryingCount: ccc)
        let corrected = base * ambient * bundle
        let usablePerRun = min(corrected, termCap)
        let usableTotal = usablePerRun * Double(runs)
        let limitedByTermination = corrected > termCap + 1e-9

        var warnings: [DesignWarning] = []
        if limitedByTermination {
            warnings.append(DesignWarning(
                severity: .caution,
                message: "\(input.insulation.displayName) insulation was used for correction/adjustment, but usable ampacity is capped by the \(input.termination.displayName) termination column (110.14(C)).",
                provenance: .codeRequirement
            ))
        }

        let load = try input.loadAmps.map { try Positive.require($0, name: "Load current") }
        let required = load.map { input.continuousLoad ? $0 * 1.25 : $0 }
        let ocpdPlan = ocpdGuidance(
            usableTotal: usableTotal,
            requiredAmpacity: required,
            size: input.size,
            material: input.material
        )

        var passes: Bool?
        var margin: Double?
        if let load, let need = required {
            // Two separate checks (210.19(A)(1), 215.2(A)(1)): 125 % of a continuous load against the terminal
            // column before derating, and the load itself against the derated ampacity.
            let terminalTotal = termCap * Double(runs)
            let terminalsOK = terminalTotal + 1e-9 >= need
            let carriesLoad = usableTotal + 1e-9 >= load
            // The device is still rated for 125 % (210.20(A), 215.3), and 240.4 has to allow it on this conductor.
            let device = NECTables.nextStandardOCPD(need)
            let protectable = usableTotal + 1e-9 >= need
                || (device.flatMap { wanted in ocpdPlan.conductorCeiling.map { wanted <= $0 } } ?? false)
            passes = terminalsOK && carriesLoad && protectable
            margin = min(usableTotal - load, terminalTotal - need)
            if !carriesLoad {
                warnings.append(DesignWarning(
                    severity: .critical,
                    message: "Usable ampacity \(FormatTrace.amps(usableTotal)) is below required \(FormatTrace.amps(load)).",
                    provenance: .codeRequirement
                ))
            } else if !terminalsOK {
                warnings.append(DesignWarning(
                    severity: .critical,
                    message: "A continuous load needs \(FormatTrace.amps(need)) at the terminals (125 %). The \(input.termination.displayName) column allows \(FormatTrace.amps(terminalTotal)) for this size (210.19(A)(1), 110.14(C)).",
                    provenance: .codeRequirement
                ))
            } else if !protectable {
                let wanted = device.map { "\($0) A" } ?? FormatTrace.amps(need)
                let most = ocpdPlan.conductorCeiling.map { "\($0) A" } ?? FormatTrace.amps(usableTotal)
                warnings.append(DesignWarning(
                    severity: .critical,
                    message: "This continuous load needs a \(wanted) device (125 %), and 240.4 stops at \(most) for this conductor after derating. Use the next size up.",
                    provenance: .codeRequirement
                ))
            }
        }

        let recommendedOCPD = ocpdPlan.recommended
        let nextSizeUpAllowed = ocpdPlan.nextSizeUpAllowed
        let ocpdGuidanceNote = ocpdPlan.note
        if let note = ocpdGuidanceNote {
            warnings.append(DesignWarning(severity: .info, message: note, provenance: .codeRequirement))
        }

        if passes == true, let required, let recommendedOCPD,
           let wanted = NECTables.nextStandardOCPD(required), recommendedOCPD < wanted {
            warnings.append(DesignWarning(
                severity: .caution,
                message: "The largest device this conductor may carry (\(recommendedOCPD) A, 240.4) is below the next standard rating for the load (\(wanted) A). Use a larger or additional conductor if the device must be rated for the load.",
                provenance: .codeRequirement
            ))
        }

        var ocpdOK: Bool?
        if let ocpd = input.ocpdAmps {
            let device = try Positive.require(ocpd, name: "OCPD rating")
            if let smallMax = smallConductorMaxOCPD(size: input.size, material: input.material), device > Double(smallMax) + 1e-9 {
                ocpdOK = false
                warnings.append(DesignWarning(
                    severity: .critical,
                    message: "240.4(D) generally limits \(NECTables.wireLabel(input.size)) \(input.material.displayName) overcurrent protection to \(smallMax) A unless an exception applies.",
                    provenance: .codeRequirement
                ))
            } else {
                let ceiling = ocpdPlan.conductorCeiling.map(Double.init) ?? usableTotal
                ocpdOK = device <= ceiling + 1e-9
                if ocpdOK == false {
                    warnings.append(DesignWarning(
                        severity: .critical,
                        message: "OCPD \(FormatTrace.amps(device)) exceeds the conductor protection ceiling \(FormatTrace.amps(ceiling)) for this size under the 240.4 rules applied here.",
                        provenance: .codeRequirement
                    ))
                }
            }
        }

        let next = nextLargerSize(after: input.size, material: input.material)

        let trace: [CalculationTraceStep] = [
            CalculationTraceStep(
                id: "base",
                title: "Base table ampacity",
                value: base,
                displayValue: FormatTrace.amps(base),
                provenance: .codeRequirement,
                citation: NECAmpacityFactors.tableCitation,
                note: "\(input.insulation.displayName) column"
            ),
            CalculationTraceStep(
                id: "ambient",
                title: "Temperature correction",
                value: base * ambient,
                displayValue: "×\(FormatTrace.number(ambient, digits: 2))",
                factor: ambient,
                provenance: .codeRequirement,
                citation: NECAmpacityFactors.ambientCitation,
                note: "Ambient \(FormatTrace.number(input.ambientC, digits: 0)) °C"
            ),
            CalculationTraceStep(
                id: "ccc",
                title: "CCC adjustment",
                value: corrected,
                displayValue: "×\(FormatTrace.number(bundle, digits: 2))",
                factor: bundle,
                provenance: .codeRequirement,
                citation: NECAmpacityFactors.cccCitation,
                note: "\(ccc) current-carrying"
            ),
            CalculationTraceStep(
                id: "termination",
                title: "Terminal temperature limit",
                value: termCap,
                displayValue: FormatTrace.amps(termCap),
                provenance: .codeRequirement,
                citation: NECAmpacityFactors.terminationCitation,
                note: "\(input.termination.displayName) column"
            ),
            CalculationTraceStep(
                id: "usable",
                title: "Final allowable ampacity",
                value: usableTotal,
                displayValue: FormatTrace.amps(usableTotal),
                provenance: .codeRequirement,
                citation: NECAmpacityFactors.tableCitation,
                note: runs > 1 ? "\(runs) parallel runs × \(FormatTrace.amps(usablePerRun))" : "Per conductor / raceway set"
            ),
        ]

        return AmpacityDeratingResult(
            size: input.size,
            label: NECTables.wireLabel(input.size),
            material: input.material,
            insulation: input.insulation,
            termination: input.termination,
            ambientC: input.ambientC,
            currentCarryingCount: ccc,
            parallelRuns: runs,
            continuousLoad: input.continuousLoad,
            baseAmpacity: base,
            ambientFactor: ambient,
            cccFactor: bundle,
            correctedAmpacity: corrected,
            terminationCap: termCap,
            usablePerRun: usablePerRun,
            usableTotal: usableTotal,
            limitedByTermination: limitedByTermination,
            loadAmps: input.loadAmps.flatMap { $0.isFinite && $0 > 0 ? $0 : nil },
            requiredAmpacity: required,
            requiredUsableAmps: load,
            passesLoad: passes,
            marginAmps: margin,
            recommendedOCPD: recommendedOCPD,
            nextSizeUpAllowed: nextSizeUpAllowed,
            ocpdGuidanceNote: ocpdGuidanceNote,
            ocpdOK: ocpdOK,
            nextLargerSize: next,
            parallelEligible: parallelEligible,
            trace: trace,
            warnings: warnings,
            citations: [
                NECAmpacityFactors.tableCitation,
                NECAmpacityFactors.ambientCitation,
                NECAmpacityFactors.cccCitation,
                NECAmpacityFactors.terminationCitation,
            ],
            formula: "I_allow = min(I_base × F_ambient × F_CCC, I_termination) × parallel runs"
        )
    }

    public static func selectConductor(
        loadAmps: Double,
        material: ConductorMaterial,
        insulation: ConductorTempColumn = .c90,
        termination: ConductorTempColumn = .c75,
        ambientC: Double = 30,
        currentCarryingCount: Int = 3,
        parallelRuns: Int = 1,
        continuousLoad: Bool = false,
        minimumSize: String? = nil
    ) throws -> ConductorSelectionResult {
        let amps = try Positive.require(loadAmps, name: "Load current")
        let required = continuousLoad ? amps * 1.25 : amps
        let runs = try WholeCount.parse(Double(parallelRuns), name: "Parallel runs")

        var selected: AmpacityDeratingResult?
        let order = NECTables.wireSizeOrder
        var minimumIndex = 0
        if let minimumSize {
            guard let found = order.firstIndex(of: minimumSize) else {
                throw CalcError.notListed("Minimum conductor size \(minimumSize) is not a listed size.")
            }
            minimumIndex = found
        }
        for (index, size) in order.enumerated() {
            if index < minimumIndex { continue }
            guard NECAmpacityFactors.ampacity(size: size, material: material, column: insulation) != nil else { continue }
            // 310.10(G): paralleled conductors are 1/0 AWG and larger. Skip smaller sizes rather than
            // letting `evaluate` throw on the first one and abort the whole selection.
            if runs > 1, !isParallelEligible(size: size) { continue }
            let result = try evaluate(AmpacityDeratingInput(
                size: size,
                material: material,
                insulation: insulation,
                termination: termination,
                ambientC: ambientC,
                currentCarryingCount: currentCarryingCount,
                parallelRuns: runs,
                continuousLoad: continuousLoad,
                loadAmps: amps
            ))
            if result.passesLoad == true {
                selected = result
                break
            }
        }
        guard let pick = selected else {
            throw CalcError.notListed(
                "Load \(FormatTrace.amps(amps)) (required \(FormatTrace.amps(required))) exceeds 1000 kcmil \(material.displayName) under these conditions. Increase parallel runs or relax ambient/CCC."
            )
        }

        var next: AmpacityDeratingResult?
        if let nextSize = pick.nextLargerSize {
            next = try? evaluate(AmpacityDeratingInput(
                size: nextSize,
                material: material,
                insulation: insulation,
                termination: termination,
                ambientC: ambientC,
                currentCarryingCount: currentCarryingCount,
                parallelRuns: runs,
                continuousLoad: continuousLoad,
                loadAmps: amps
            ))
        }

        return ConductorSelectionResult(
            loadAmps: amps,
            requiredAmpacity: required,
            continuousLoad: continuousLoad,
            material: material,
            insulation: insulation,
            termination: termination,
            ambientC: ambientC,
            currentCarryingCount: currentCarryingCount,
            parallelRuns: runs,
            selected: pick,
            nextLarger: next,
            formula: continuousLoad
                ? "Terminals ≥ 1.25 × load before derating; Table 310.16 × 310.15 factors ≥ load (210.19(A)(1))"
                : "Required = load; size by Table 310.16 with 310.15 factors and 110.14(C) cap"
        )
    }

    /// A branch-circuit conductor together with the overcurrent device it is paired with.
    public struct BranchConductorSelection: Equatable, Sendable {
        public var selection: ConductorSelectionResult
        /// Standard device at or above `ocpdBasisAmps`, or nil when none is listed.
        public var ocpdAmps: Int?
        /// True when the ampacity pick alone would have been paired with a device its conductor may not carry.
        public var upsizedForProtection: Bool
    }

    /// Picks the smallest conductor that carries the load **and** may be protected by the device the tool suggests.
    ///
    /// Ampacity and device are not independent. NEC 240.4(D) caps small conductors (14 Cu 15 A, 12 Cu 20 A,
    /// 10 Cu 30 A, 12 Al 15 A, 10 Al 25 A), and above 800 A 240.4(C) requires ampacity ≥ the device rating.
    /// Where the suggested device breaks either limit the conductor is upsized one size at a time.
    /// Not for motor circuits (240.4(G) / 430.52).
    public static func selectBranchConductor(
        loadAmps: Double,
        ocpdBasisAmps: Double,
        material: ConductorMaterial,
        insulation: ConductorTempColumn = .c90,
        termination: ConductorTempColumn = .c75,
        ambientC: Double = 30,
        currentCarryingCount: Int = 3,
        continuousLoad: Bool = false
    ) throws -> BranchConductorSelection {
        let basis = try Positive.require(ocpdBasisAmps, name: "Overcurrent device basis")
        let ocpd = NECTables.nextStandardOCPD(basis)
        var minimumSize: String?
        var upsized = false
        while true {
            let selection = try selectConductor(
                loadAmps: loadAmps,
                material: material,
                insulation: insulation,
                termination: termination,
                ambientC: ambientC,
                currentCarryingCount: currentCarryingCount,
                parallelRuns: 1,
                continuousLoad: continuousLoad,
                minimumSize: minimumSize
            )
            guard let ocpd else {
                return BranchConductorSelection(selection: selection, ocpdAmps: nil, upsizedForProtection: upsized)
            }
            let size = selection.selected.size
            // Same ceiling `evaluate` applies: 240.4(D) small-conductor cap, the conductor's own standard rating,
            // 240.4(B)(3) next-size-up only up to 800 A, and ampacity >= device above 800 A (240.4(C)).
            let ceiling = ocpdGuidance(
                usableTotal: selection.selected.usableTotal,
                requiredAmpacity: nil,
                size: size,
                material: material
            ).conductorCeiling
            if let ceiling, ocpd <= ceiling {
                return BranchConductorSelection(selection: selection, ocpdAmps: ocpd, upsizedForProtection: upsized)
            }
            guard let larger = nextLargerSize(after: size, material: material) else {
                throw CalcError.notListed(
                    "No listed \(material.displayName) conductor can be protected by a \(ocpd) A device for this load under 240.4. Reduce the load or split the circuit."
                )
            }
            minimumSize = larger
            upsized = true
        }
    }

    static func nextLargerSize(after size: String, material: ConductorMaterial) -> String? {
        guard let idx = NECTables.wireSizeOrder.firstIndex(of: size) else { return nil }
        for candidate in NECTables.wireSizeOrder.dropFirst(idx + 1) {
            if NECAmpacityFactors.ampacity(size: candidate, material: material, column: .c75) != nil {
                return candidate
            }
        }
        return nil
    }

    /// 240.4(B)(3): highest device rating that may be taken as the next size up from the conductor ampacity.
    public static let nextSizeUpLimitAmps = 800

    /// 240.4(D) small-conductor limits — material-specific.
    public static func smallConductorMaxOCPD(size: String, material: ConductorMaterial) -> Int? {
        switch (material, size) {
        case (.copper, "14"): return 15
        case (.copper, "12"): return 20
        case (.copper, "10"): return 30
        case (.aluminum, "12"): return 15
        case (.aluminum, "10"): return 25
        default: return nil
        }
    }

    public static func isParallelEligible(size: String) -> Bool {
        guard let cm = NECTables.circularMils[size],
              let minParallel = NECTables.circularMils["1/0"]
        else { return false }
        return cm + 1e-9 >= minParallel
    }

    /// Conductor protection ceiling and optional next-size-up under 240.4(B)/(D).
    private struct OCPDPlan {
        var recommended: Int?
        var conductorCeiling: Int?
        var nextSizeUpAllowed: Bool
        var note: String?
    }

    private static func ocpdGuidance(
        usableTotal: Double,
        requiredAmpacity: Double?,
        size: String,
        material: ConductorMaterial
    ) -> OCPDPlan {
        let smallMax = smallConductorMaxOCPD(size: size, material: material)
        let atOrBelow = NECTables.largestStandardOCPD(atOrBelow: usableTotal)

        if let smallMax {
            let ceiling = min(smallMax, atOrBelow ?? smallMax)
            let loadNext = requiredAmpacity.flatMap { NECTables.nextStandardOCPD($0) }
            let recommended = loadNext.map { min($0, ceiling) } ?? ceiling
            return OCPDPlan(
                recommended: recommended,
                conductorCeiling: ceiling,
                nextSizeUpAllowed: false,
                note: "240.4(D) limits \(NECTables.wireLabel(size)) \(material.displayName) to \(smallMax) A unless an exception applies. Next-size-up under 240.4(B) is not offered for this size."
            )
        }

        if let exact = atOrBelow, abs(Double(exact) - usableTotal) <= 1e-9 {
            // Ampacity is itself a standard rating: the device may never exceed it, even when the load is higher
            // (that case already raises a critical "usable ampacity below required" warning).
            let loadNext = requiredAmpacity.flatMap { NECTables.nextStandardOCPD($0) }
            return OCPDPlan(
                recommended: loadNext.map { min($0, exact) } ?? exact,
                conductorCeiling: exact,
                nextSizeUpAllowed: false,
                note: nil
            )
        }

        let nextAboveUsable = NECTables.nextStandardOCPD(usableTotal + 1e-9)
        // 240.4(B)(3): the next higher standard rating is allowed only if it does not exceed 800 A.
        // Above 800 A, 240.4(C) requires the conductor ampacity to be at least the device rating.
        let nextSizeOK = nextAboveUsable.map { $0 <= nextSizeUpLimitAmps } == true
            && (atOrBelow == nil || nextAboveUsable != atOrBelow)
        let ceiling = nextSizeOK ? (nextAboveUsable ?? atOrBelow) : atOrBelow
        let loadNext = requiredAmpacity.flatMap { NECTables.nextStandardOCPD($0) }
        let recommended: Int?
        if let loadNext, let ceiling, loadNext <= ceiling {
            recommended = loadNext
        } else {
            recommended = ceiling
        }
        let note: String?
        if nextSizeOK, let nextAboveUsable, let atOrBelow {
            note = "Usable \(FormatTrace.amps(usableTotal)) is between standard ratings \(atOrBelow) A and \(nextAboveUsable) A. 240.4(B) next-size-up may apply when the ampacity does not correspond to a standard OCPD — confirm conditions and exceptions."
        } else {
            note = nil
        }
        return OCPDPlan(
            recommended: recommended,
            conductorCeiling: ceiling,
            nextSizeUpAllowed: nextSizeOK,
            note: note
        )
    }
}

/// One stage on the derating stack. Ampacity is the circuit total
/// (per conductor × parallel runs). `perConductorAmps` is the trace value.
public struct DeratingStackStage: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var ampacity: Double
    public var perConductorAmps: Double

    public init(id: String, title: String, ampacity: Double, perConductorAmps: Double) {
        self.id = id
        self.title = title
        self.ampacity = ampacity
        self.perConductorAmps = perConductorAmps
    }
}

/// How usable ampacity sits against the required current this tool already reports.
/// No near-miss band: the result is meets or below, or there is no load to compare.
public enum DeratingStackVerdict: Equatable, Sendable {
    case notCompared
    case meetsRequired
    case belowRequired
}

/// Numbers for `DeratingStack`. Four stages, same math as the ampacity trace:
/// 310.16 base, ambient correction, CCC bundling, then the 110.14(C) cap.
/// Bundling and the terminal stage are never longer than the stage before them.
/// Ambient can be longer than the base when the correction factor is above 1.
public struct DeratingStackReadout: Equatable, Sendable {
    public static let stageIDs = ["base", "ambient", "bundling", "terminal"]

    /// Spoken and shown after the ampacity numbers.
    public static let methodLine = "Table 310.16, then ambient correction, bundling, and the 110.14(C) cap."

    public var stages: [DeratingStackStage]
    /// The load the usable total has to carry. Nil when no load was entered.
    public var designCurrent: Double?
    /// 125 % of a continuous load, checked at the terminals before derating. Nil for other loads.
    public var terminalNeedAmps: Double?
    public var verdict: DeratingStackVerdict
    public var parallelRuns: Int
    public var usableAmps: Double
    public var limitedByTermination: Bool
    public var terminationColumn: String
    public var terminationCapAmps: Double

    public init?(result: AmpacityDeratingResult) {
        let runs = result.parallelRuns
        guard runs >= 1,
              result.baseAmpacity.isFinite, result.baseAmpacity > 0,
              result.ambientFactor.isFinite, result.ambientFactor > 0,
              result.cccFactor.isFinite, result.cccFactor > 0, result.cccFactor <= 1 + 1e-12,
              result.correctedAmpacity.isFinite, result.correctedAmpacity > 0,
              result.usablePerRun.isFinite, result.usablePerRun > 0,
              result.usableTotal.isFinite, result.usableTotal > 0,
              result.terminationCap.isFinite, result.terminationCap > 0
        else { return nil }

        let base = result.baseAmpacity
        let afterAmbient = base * result.ambientFactor
        let afterBundling = result.correctedAmpacity
        let afterTerminal = result.usablePerRun
        guard afterAmbient.isFinite, afterAmbient > 0,
              afterBundling <= afterAmbient + 1e-6,
              afterTerminal <= afterBundling + 1e-6,
              abs(afterTerminal * Double(runs) - result.usableTotal) <= 1e-4
        else { return nil }

        let multiplier = Double(runs)
        stages = [
            DeratingStackStage(id: "base", title: "310.16", ampacity: base * multiplier, perConductorAmps: base),
            DeratingStackStage(id: "ambient", title: "Ambient", ampacity: afterAmbient * multiplier, perConductorAmps: afterAmbient),
            DeratingStackStage(id: "bundling", title: "Bundling", ampacity: afterBundling * multiplier, perConductorAmps: afterBundling),
            DeratingStackStage(id: "terminal", title: "110.14(C)", ampacity: afterTerminal * multiplier, perConductorAmps: afterTerminal),
        ]
        let required = result.requiredUsableAmps
        terminalNeedAmps = result.continuousLoad ? result.requiredAmpacity : nil
        if let required, required.isFinite, required > 0 {
            designCurrent = required
            if let passes = result.passesLoad {
                verdict = passes ? .meetsRequired : .belowRequired
            } else {
                verdict = result.usableTotal + 1e-9 >= required ? .meetsRequired : .belowRequired
            }
        } else {
            designCurrent = nil
            verdict = .notCompared
        }
        parallelRuns = runs
        usableAmps = result.usableTotal
        limitedByTermination = result.limitedByTermination
        terminationColumn = result.termination.displayName
        terminationCapAmps = result.terminationCap
    }

    public var usableLabel: String { Self.ampsLabel(usableAmps) }
    public var designCurrentLabel: String? { designCurrent.map(Self.ampsLabel) }
    public var terminationCapLabel: String { Self.ampsLabel(terminationCapAmps) }

    public var scaleAmpacity: Double {
        let peak = stages.map(\.ampacity).max() ?? usableAmps
        guard let designCurrent else { return peak }
        return max(peak, designCurrent)
    }

    /// Share of the common scale. Terminal is never a larger share than bundling.
    public func plottedFraction(stageID: String) -> Double? {
        guard scaleAmpacity > 0, let stage = stages.first(where: { $0.id == stageID }) else { return nil }
        return stage.ampacity / scaleAmpacity
    }

    public var clampSentence: String {
        if limitedByTermination {
            return "Clamped at the \(terminationColumn) column, \(terminationCapLabel)."
        }
        return "\(terminationColumn) column \(terminationCapLabel) does not reduce ampacity."
    }

    /// The second check a continuous load needs, in words, because the bars only show the derated path.
    public var terminalClause: String? {
        guard let need = terminalNeedAmps else { return nil }
        let allowed = terminationCapAmps * Double(parallelRuns)
        let verb = allowed + 1e-9 >= need ? "and allow" : "but allow only"
        return "Continuous load: the terminals need \(Self.ampsLabel(need)) (125%) \(verb) \(Self.ampsLabel(allowed))."
    }

    public var perConductorClause: String? {
        guard parallelRuns > 1 else { return nil }
        let parts = stages.map { "\($0.title) \(Self.ampsLabel($0.perConductorAmps))" }
        return "Per conductor: \(parts.joined(separator: ", "))."
    }

    /// Visible line under the stack. The same words close the VoiceOver summary.
    public var caption: String {
        var parts: [String] = []
        if parallelRuns > 1 {
            parts.append("\(parallelRuns) parallel runs.")
            if let perConductorClause {
                parts.append(perConductorClause)
            }
        }
        if let terminalClause { parts.append(terminalClause) }
        parts.append(clampSentence)
        parts.append(Self.methodLine)
        return parts.joined(separator: " ")
    }

    /// VoiceOver. Usable amps and required amps first, then each stage, then the method.
    public var announcement: String {
        let lead: String
        if let designCurrentLabel {
            lead = "\(usableLabel) usable, \(designCurrentLabel) required."
        } else {
            lead = "\(usableLabel) usable."
        }
        let stageSentence = stages.map { "\($0.title) \(Self.ampsLabel($0.ampacity))" }.joined(separator: ". ") + "."
        var parts = [lead, stageSentence]
        switch verdict {
        case .meetsRequired:
            parts.append("Meets required.")
        case .belowRequired:
            parts.append("Below required.")
        case .notCompared:
            break
        }
        parts.append(caption)
        return parts.joined(separator: " ")
    }

    /// Same rounding as the Toolbox `Format.amps` / `Format.volts` rows, so the picture and the result cannot drift.
    public static func ampsLabel(_ value: Double) -> String { siLabel(value, unit: "A") }

    public static func siLabel(_ value: Double, unit: String) -> String {
        guard value.isFinite else { return "—" }
        let magnitude = abs(value)
        if magnitude == 0 { return "0 \(unit)" }
        let decade = floor(log10(magnitude) / 3) * 3
        let clamped = min(12.0, max(-12.0, decade))
        let scaled = magnitude / pow(10, clamped)
        let prefix: String
        switch Int(clamped) {
        case 12: prefix = "T"
        case 9: prefix = "G"
        case 6: prefix = "M"
        case 3: prefix = "k"
        case 0: prefix = ""
        case -3: prefix = "m"
        case -6: prefix = "µ"
        case -9: prefix = "n"
        case -12: prefix = "p"
        default: prefix = ""
        }
        let digits = scaled >= 100 ? 0 : (scaled >= 10 ? 1 : 2)
        let signed = value < 0 ? -scaled : scaled
        let body = grouped(signed, digits: digits)
        return prefix.isEmpty ? "\(body) \(unit)" : "\(body) \(prefix)\(unit)"
    }

    private static func grouped(_ value: Double, digits: Int) -> String {
        guard value.isFinite else { return "—" }
        let magnitude = abs(value)
        if magnitude >= 1_000_000 { return String(format: "%.2e", value) }
        if magnitude != 0 && magnitude < 0.001 { return String(format: "%.3e", value) }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? "—"
    }
}

/// Tiny formatting helpers inside BeckifyMath (UI Format lives in the app).
enum FormatTrace {
    static func amps(_ value: Double) -> String {
        let digits = value >= 1000 ? 0 : value >= 10 ? 1 : 2
        return "\(trimmed(value, digits: digits)) A"
    }

    /// Rounded the way people round (31.25 is 31.3), without a “.0” that adds nothing.
    static func trimmed(_ value: Double, digits: Int) -> String {
        let scale = pow(10, Double(digits))
        var text = String(format: "%.\(digits)f", (value * scale).rounded() / scale)
        guard text.contains(".") else { return text }
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    static func number(_ value: Double, digits: Int) -> String {
        String(format: "%.\(digits)f", value)
    }

    static func volts(_ value: Double) -> String {
        String(format: "%.1f V", value)
    }

    static func percent(_ value: Double) -> String {
        String(format: "%.2f %%", value)
    }
}

// Preserve legacy row/result types used by the UI table card.
public struct AmpacityRow: Equatable, Sendable {
    public var size: String
    public var label: String
    public var copper75C: Int?
    public var aluminum75C: Int?

    public init(size: String, label: String, copper75C: Int?, aluminum75C: Int?) {
        self.size = size
        self.label = label
        self.copper75C = copper75C
        self.aluminum75C = aluminum75C
    }
}

public struct WireSizeResult: Equatable, Sendable {
    public var loadAmps: Double
    public var material: ConductorMaterial
    public var size: String
    public var label: String
    public var ampacity: Int
    public var formula: String

    public init(loadAmps: Double, material: ConductorMaterial, size: String, label: String, ampacity: Int, formula: String) {
        self.loadAmps = loadAmps
        self.material = material
        self.size = size
        self.label = label
        self.ampacity = ampacity
        self.formula = formula
    }
}
