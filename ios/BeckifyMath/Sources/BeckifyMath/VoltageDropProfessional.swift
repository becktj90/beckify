import Foundation

public struct VoltageDropSizingInput: Equatable, Sendable {
    public var system: ElectricalSystem
    public var supplyVolts: Double
    public var current: Double
    public var oneWayFeet: Double
    public var size: String
    public var material: ConductorMaterial
    public var parallelRuns: Int
    public var targetDropPercent: Double
    public var method: VoltageDropMethod

    public init(
        system: ElectricalSystem,
        supplyVolts: Double,
        current: Double,
        oneWayFeet: Double,
        size: String,
        material: ConductorMaterial,
        parallelRuns: Int = 1,
        targetDropPercent: Double = 3,
        method: VoltageDropMethod = .kFactorApproximation
    ) {
        self.system = system
        self.supplyVolts = supplyVolts
        self.current = current
        self.oneWayFeet = oneWayFeet
        self.size = size
        self.material = material
        self.parallelRuns = parallelRuns
        self.targetDropPercent = targetDropPercent
        self.method = method
    }
}

public enum VoltageDropMethod: String, Codable, CaseIterable, Sendable, Hashable {
    case kFactorApproximation

    public var displayName: String {
        switch self {
        case .kFactorApproximation:
            return "Field K approximation (~75 °C)"
        }
    }

    public var provenance: ResultProvenance { .engineeringApproximation }
}

public struct VoltageDropCandidate: Equatable, Sendable {
    public var size: String
    public var label: String
    public var dropVolts: Double
    public var dropPercent: Double
    public var receivingVolts: Double
    public var ampacity75C: Int?
    public var ampacityOK: Bool
    public var meetsTarget: Bool
    public var meetsAllConstraints: Bool
    public var lossWatts: Double?
}

public struct VoltageDropSizingResult: Equatable, Sendable {
    public var system: ElectricalSystem
    public var material: ConductorMaterial
    public var size: String
    public var label: String
    public var parallelRuns: Int
    public var method: VoltageDropMethod

    public var dropVolts: Double
    public var dropPercent: Double
    public var receivingVolts: Double
    public var supplyVolts: Double
    public var loadAmps: Double
    public var oneWayFeet: Double

    public var meets3Percent: Bool
    public var meets5Percent: Bool
    public var meetsTarget: Bool
    public var targetDropPercent: Double

    public var ampacity75C: Int?
    public var ampacityOK: Bool
    public var ampacityMinimumSize: String?
    public var voltageDropMinimumSize: String?
    public var recommendedSize: String?
    public var recommendedLabel: String?

    public var conductorLossWatts: Double?
    public var candidates: [VoltageDropCandidate]
    public var warnings: [DesignWarning]
    public var citations: [CodeCitation]
    public var formula: String

    /// Compatibility projection for existing UI / diagrams.
    public var legacy: VoltageDropResult {
        VoltageDropResult(
            dropVolts: dropVolts,
            dropPercent: dropPercent,
            receivingVolts: receivingVolts,
            meets3Percent: meets3Percent,
            meets5Percent: meets5Percent,
            conductorSize: size,
            conductorLabel: label,
            ampacity75C: ampacity75C,
            ampacityOK: ampacityOK,
            formula: formula
        )
    }

    public var seedFromAmpacityCompatible: ConductorDesignSeed {
        ConductorDesignSeed(
            sourceToolID: "voltageDrop",
            sourceSummary: "\(label) \(FormatTrace.percent(dropPercent)) drop",
            loadAmps: loadAmps,
            material: material,
            size: recommendedSize ?? size,
            system: system,
            supplyVolts: supplyVolts,
            oneWayFeet: oneWayFeet,
            parallelRuns: parallelRuns
        )
    }
}

/// Professional voltage-drop / conductor-sizing workflow built on field K
/// (≈12.9 Cu / 21.2 Al near 75 °C). That K is effective resistivity, not
/// Chapter 9 Table 9. Table 9 is AC impedance. This path does not claim an
/// exact R·cosθ + X·sinθ result.
public enum VoltageDropSizing {
    private static let kCitation = CodeCitation(
        articleOrTable: "Field K ≈ 12.9 Cu / 21.2 Al",
        units: "V",
        sourceDescription: "Approximate effective resistivity near 75 °C. Not Chapter 9 Table 9. Large or long 480 V feeders want Table 8 R + Table 9 X."
    )

    private static let noteCitation = CodeCitation(
        articleOrTable: "215.2(A)(1) Informational Note / 210.19(A) Informational Note",
        units: "%",
        sourceDescription: "3% branch / 5% feeder+branch informational voltage-drop guidance — not a universal mandatory limit"
    )

    public static func calculate(_ input: VoltageDropSizingInput) throws -> VoltageDropSizingResult {
        let i = try Positive.require(input.current, name: "Current")
        let length = try Positive.require(input.oneWayFeet, name: "One-way length")
        let vs = try Positive.require(input.supplyVolts, name: "Supply voltage")
        let target = try Positive.require(input.targetDropPercent, name: "Target voltage drop")
        let runs = try WholeCount.parse(Double(max(input.parallelRuns, 1)), name: "Parallel runs")
        guard let cm = NECTables.circularMils[input.size] else {
            throw CalcError.notListed("Unknown conductor size \(input.size).")
        }

        let selected = try candidate(
            system: input.system,
            current: i,
            oneWayFeet: length,
            supplyVolts: vs,
            size: input.size,
            material: input.material,
            parallelRuns: runs,
            targetDropPercent: target
        )

        let ampMin = try? WireAmpacity.selectConductor(
            loadAmps: i,
            material: input.material,
            insulation: .c75,
            termination: .c75,
            ambientC: 30,
            currentCarryingCount: 3,
            parallelRuns: runs,
            continuousLoad: false
        ).selected.size

        var vdMin: String?
        var recommended: String?
        var candidates: [VoltageDropCandidate] = []
        for size in NECTables.wireSizeOrder where NECTables.circularMils[size] != nil {
            guard NECTables.ampacity75C(size: size, material: input.material) != nil else { continue }
            // 310.10(G): never recommend paralleled conductors smaller than 1/0 AWG.
            if runs > 1, !WireAmpacity.isParallelEligible(size: size) { continue }
            let row = try candidate(
                system: input.system,
                current: i,
                oneWayFeet: length,
                supplyVolts: vs,
                size: size,
                material: input.material,
                parallelRuns: runs,
                targetDropPercent: target
            )
            candidates.append(row)
            if vdMin == nil, row.meetsTarget { vdMin = size }
            if recommended == nil, row.meetsAllConstraints { recommended = size }
        }

        var warnings: [DesignWarning] = [
            DesignWarning(
                severity: .info,
                message: "Field K (≈12.9 Cu / 21.2 Al near 75 °C) is an effective-resistivity estimate, not Chapter 9 Table 9 and not an exact AC impedance (R·cosθ + X·sinθ) calculation.",
                provenance: .engineeringApproximation
            ),
            DesignWarning(
                severity: .info,
                message: "3% and 5% voltage-drop figures are informational notes, not universal mandatory NEC limits.",
                provenance: .informationalNote
            ),
        ]
        if !selected.ampacityOK {
            warnings.append(DesignWarning(
                severity: .critical,
                message: "Selected \(selected.label) 75 °C ampacity does not meet the \(FormatTrace.amps(i)) load (≤3 CCC, 30 °C ambient check).",
                provenance: .codeRequirement
            ))
        }
        if !selected.meetsTarget {
            warnings.append(DesignWarning(
                severity: .caution,
                message: "Drop \(FormatTrace.percent(selected.dropPercent)) exceeds the preferred target \(FormatTrace.percent(target)).",
                provenance: .designPreference
            ))
        }
        let twoAwgCM = NECTables.circularMils["2"] ?? 66_360
        if cm + 1e-9 >= twoAwgCM, vs >= 440, length >= 100 {
            warnings.append(DesignWarning(
                severity: .caution,
                message: "This run is 2 AWG or larger on a long 480 V-class feeder. Reactance matters — use Chapter 9 Table 8 R plus Table 9 X. Steel raceway takes the higher Table 9 X column. Enter operating amps here; ampacity is still continuous × 1.25 and the 110.14(C) cap.",
                provenance: .engineeringApproximation
            ))
        }
        if runs > 1, let minParallel = NECTables.circularMils["1/0"], cm + 1e-9 < minParallel {
            warnings.append(DesignWarning(
                severity: .critical,
                message: "Paralleling generally requires 1/0 AWG and larger (310.10(G)).",
                provenance: .codeRequirement
            ))
        }

        let formula = input.system == .threePhase
            ? "VD ≈ (√3 × K × I × L) / (CM × parallel runs)    [K-factor approximation]"
            : "VD ≈ (2 × K × I × L) / (CM × parallel runs)    [K-factor approximation]"

        return VoltageDropSizingResult(
            system: input.system,
            material: input.material,
            size: input.size,
            label: selected.label,
            parallelRuns: runs,
            method: input.method,
            dropVolts: selected.dropVolts,
            dropPercent: selected.dropPercent,
            receivingVolts: selected.receivingVolts,
            supplyVolts: vs,
            loadAmps: i,
            oneWayFeet: length,
            meets3Percent: selected.dropPercent <= 3,
            meets5Percent: selected.dropPercent <= 5,
            meetsTarget: selected.meetsTarget,
            targetDropPercent: target,
            ampacity75C: selected.ampacity75C,
            ampacityOK: selected.ampacityOK,
            ampacityMinimumSize: ampMin,
            voltageDropMinimumSize: vdMin,
            recommendedSize: recommended,
            recommendedLabel: recommended.map(NECTables.wireLabel),
            conductorLossWatts: selected.lossWatts,
            candidates: candidates,
            warnings: warnings,
            citations: [kCitation, noteCitation, NECAmpacityFactors.tableCitation],
            formula: formula
        )
    }

    private static func candidate(
        system: ElectricalSystem,
        current: Double,
        oneWayFeet: Double,
        supplyVolts: Double,
        size: String,
        material: ConductorMaterial,
        parallelRuns: Int,
        targetDropPercent: Double
    ) throws -> VoltageDropCandidate {
        guard let cm = NECTables.circularMils[size] else {
            throw CalcError.notListed("Unknown conductor size \(size).")
        }
        let m = system.voltageDropMultiplier
        let k = material.resistivityK
        let vd = m * k * current * oneWayFeet / (cm * Double(parallelRuns))
        let pct = vd / supplyVolts * 100
        let amp = NECTables.ampacity75C(size: size, material: material)
        let ampOK = amp.map { Double($0) * Double(parallelRuns) + 1e-9 >= current } ?? false
        let meetsTarget = pct <= targetDropPercent + 1e-9
        let paths = system == .threePhase ? 3.0 : 2.0
        // Approximate I²R using K/CM as Ω/ft DC resistance proxy for loss estimate.
        let rOneWay = (k / cm) * oneWayFeet / Double(parallelRuns)
        let loss = paths * current * current * rOneWay

        return VoltageDropCandidate(
            size: size,
            label: NECTables.wireLabel(size),
            dropVolts: vd,
            dropPercent: pct,
            receivingVolts: supplyVolts - vd,
            ampacity75C: amp,
            ampacityOK: ampOK,
            meetsTarget: meetsTarget,
            meetsAllConstraints: ampOK && meetsTarget,
            lossWatts: loss.isFinite ? loss : nil
        )
    }
}

extension VoltageDrop {
    public static func calculate(
        system: ElectricalSystem,
        current: Double,
        oneWayFeet: Double,
        supplyVolts: Double,
        size: String,
        material: ConductorMaterial,
        parallelRuns: Int,
        targetDropPercent: Double
    ) throws -> VoltageDropSizingResult {
        try VoltageDropSizing.calculate(
            VoltageDropSizingInput(
                system: system,
                supplyVolts: supplyVolts,
                current: current,
                oneWayFeet: oneWayFeet,
                size: size,
                material: material,
                parallelRuns: parallelRuns,
                targetDropPercent: targetDropPercent
            )
        )
    }
}

/// Shared result → visual mapping for the NEC voltage-drop strip and result rows.
///
/// Table % and chart % both read `dropPercent` from the sizing result. Never feed
/// `dropVolts` into a percent slot (the classic 480 V / 45 A / 250 ft / #4 Cu case
/// is ~6.02 V / ~1.25% — wiring volts into the strip made the chart read ~6%).
///
/// This form is a single run. It does not collect a separate feeder and branch, so
/// the 5% Informational Note is labeled as this-run only — not a combined
/// feeder+branch guideline PASS.
public struct VoltageDropRunReadout: Equatable, Sendable {
    public var supplyVolts: Double
    public var dropVolts: Double
    public var receivingVolts: Double
    public var dropPercent: Double
    public var oneWayFeet: Double
    public var parallelRuns: Int
    public var targetDropPercent: Double
    public var meetsTarget: Bool
    public var meets3Percent: Bool
    public var meets5Percent: Bool
    public var ampacity75C: Int?
    public var ampacityOK: Bool

    public init?(result: VoltageDropSizingResult) {
        guard result.supplyVolts.isFinite, result.supplyVolts > 0,
              result.dropVolts.isFinite, result.dropVolts >= 0,
              result.receivingVolts.isFinite,
              result.dropPercent.isFinite, result.dropPercent >= 0,
              result.oneWayFeet.isFinite, result.oneWayFeet > 0,
              result.parallelRuns >= 1,
              result.targetDropPercent.isFinite, result.targetDropPercent > 0
        else { return nil }
        supplyVolts = result.supplyVolts
        dropVolts = result.dropVolts
        receivingVolts = result.receivingVolts
        // Chart % is always the model percent — never dropVolts.
        dropPercent = result.dropPercent
        oneWayFeet = result.oneWayFeet
        parallelRuns = result.parallelRuns
        targetDropPercent = result.targetDropPercent
        meetsTarget = result.meetsTarget
        meets3Percent = result.meets3Percent
        meets5Percent = result.meets5Percent
        ampacity75C = result.ampacity75C
        ampacityOK = result.ampacityOK
    }

    /// Same model value the Drop result row shows — the strip fill and % label use this.
    public var chartDropPercent: Double { dropPercent }

    /// Same model value the Voltage drop result row shows.
    public var chartDropVolts: Double { dropVolts }

    /// 3% Informational Note vs this single entered run (not a branch-only claim).
    public var note3Label: String { "3% informational note (this run)" }

    /// 5% Informational Note vs this single entered run. Not a combined feeder+branch check.
    public var note5Label: String { "5% informational note (this run)" }

    public var note3Value: String { meets3Percent ? "WITHIN NOTE" : "OVER NOTE" }
    public var note5Value: String { meets5Percent ? "WITHIN NOTE" : "OVER NOTE" }

    /// 310.16 75 °C column × parallel runs vs the amps entered (operating). Does not apply continuous × 1.25 or 110.14(C).
    public var ampacityRowLabel: String { "310.16 75 °C × runs (≤3 CCC, 30 °C)" }

    public var ampacityAssumptionCaption: String { Self.ampacityAssumptionFallback }

    public static let ampacityAssumptionFallback =
        "Ampacity row compares Table 310.16 75 °C × parallel runs to the amps you entered. Continuous × 1.25 and the 110.14(C) termination cap are not applied on this row."

    public var dropPercentLabel: String { NECCircuitRunReadout.percentLabel(dropPercent) }
    public var dropVoltsLabel: String { DeratingStackReadout.siLabel(dropVolts, unit: "V") }
}
