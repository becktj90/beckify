import SwiftUI
import BeckifyMath

struct WireAmpacityView: View {
    private enum TempChoice: String, CaseIterable, Identifiable {
        case c60 = "60"
        case c75 = "75"
        case c90 = "90"
        var id: String { rawValue }
        var column: ConductorTempColumn {
            switch self {
            case .c60: return .c60
            case .c75: return .c75
            case .c90: return .c90
            }
        }
        var label: String { "\(rawValue) °C" }
    }

    /// Construction / jacket family for the cross-section — not the ampacity column.
    private enum ConstructionChoice: String, CaseIterable, Identifiable {
        case thhn, xhhw, rhw
        var id: String { rawValue }
        var profile: ConductorConstructionProfile {
            switch self {
            case .thhn: return .thhn
            case .xhhw: return .xhhw
            case .rhw: return .rhw
            }
        }
        var label: String { profile.displayName }
    }

    private enum Mode: String, CaseIterable, Identifiable {
        case select = "Select size"
        case evaluate = "Evaluate size"
        var id: String { rawValue }
    }

    @EnvironmentObject private var jobs: JobStore
    @Environment(\.openRelatedTool) private var openRelated
    @StoredChoice(.wireAmpacity, "mode", default: Mode.select) private var mode
    @StoredInput(.wireAmpacity, "amps", default: "95") private var amps
    @StoredChoice(.wireAmpacity, "material", default: ConductorMaterial.copper) private var material
    @StoredChoice(.wireAmpacity, "circuit", default: EquipmentGroundingContext.none) private var circuit
    @StoredChoice(.wireAmpacity, "insulation", default: TempChoice.c90) private var insulation
    @StoredChoice(.wireAmpacity, "termination", default: TempChoice.c75) private var termination
    @StoredChoice(.wireAmpacity, "construction", default: ConstructionChoice.thhn) private var construction
    @StoredInput(.wireAmpacity, "ambient", default: "30") private var ambient
    @StoredInput(.wireAmpacity, "ccc", default: "3") private var ccc
    @StoredInput(.wireAmpacity, "runs", default: "1") private var runs
    @StoredToggle(.wireAmpacity, "continuous", default: false) private var continuous
    @StoredInput(.wireAmpacity, "size", default: "3") private var size
    @StoredInput(.wireAmpacity, "ocpd", default: "") private var ocpd
    @StoredInput(.wireAmpacity, "jobName", default: "Wire ampacity") private var jobName
    @State private var session = ExplicitCalculationState<ConductorSelectionResult>()
    @State private var evaluateSession = ExplicitCalculationState<AmpacityDeratingResult>()
    @State private var importedBanner: String?
    @State private var successTick = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sizes: [String] {
        NECTables.wireSizeOrder.filter {
            NECAmpacityFactors.ampacity(size: $0, material: material, column: .c75) != nil
        }
    }

    private var inputFingerprint: String {
        "\(mode)|\(amps)|\(material)|\(circuit)|\(insulation)|\(termination)|\(construction)|\(ambient)|\(ccc)|\(runs)|\(continuous)|\(size)|\(ocpd)"
    }

    var body: some View {
        ToolScaffold(
            toolID: .wireAmpacity,
            stickyAnswer: sticky,
            copyText: copyText,
            isResultStale: activeSessionIsStale
        ) {
            ShowWorkCard(
                toolID: .wireAmpacity,
                symbolic: "I_allow = min(I_base × F_amb × F_CCC, I_term) × runs",
                substituted: substituted,
                meaning: "Usable ampacity is the minimum of (table × ambient × CCC) and the termination column. The result names which clamp won. Ambient correction is 310.15(B)(1). CCC adjustment is 310.15(C)(1). A neutral is a CCC when it carries unbalanced or harmonic current. The EGC is in the fill, not in the CCC count. A continuous load has to pass two checks: 125% of the load at the terminals before derating, and the load itself after derating (210.19(A)(1), 215.2(A)(1)).",
                citation: "NEC 2023 Table 310.16 · 210.19(A)(1) · 215.2(A)(1) · 240.4 · 310.15(B)(1) · 310.15(C)(1) · 110.14(C) · Table 250.122."
            )

            if let importedBanner {
                Text(importedBanner)
                    .font(Theme.TypeRole.help)
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel(importedBanner)
            }

            Picker("Mode", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .segmentedControlStyle()

            Picker("Material", selection: $material) {
                ForEach(ConductorMaterial.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            .segmentedControlStyle()
            MenuField(title: "Circuit", selection: $circuit, options: EquipmentGroundingContext.allCases) { $0.displayName }
            if circuit.impliesEquipmentGround {
                Text("Opt-in: shows the NEC 2023 Table 250.122 minimum EGC beside the phase result. Leave Phase conductors only if you do not want a ground recommendation. Design aid — confirm Code / AHJ.")
                    .font(Theme.TypeRole.help)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let live = liveGroundPreview {
                    EquipmentGroundingSummary(recommendation: live)
                }
            }

            NumberField(title: "Load current", unit: "A", text: $amps, fieldID: "amps", onSubmit: calculate)
            MenuField(title: "Insulation column", selection: $insulation, options: TempChoice.allCases) { $0.label }
            MenuField(title: "Termination", selection: $termination, options: TempChoice.allCases) { $0.label }
            if termination == .c75 || termination == .c90, let load = amps.parsedDouble, load > 0, load <= 100 {
                Text("For 100 A or less, use 60 °C terminations unless the equipment is marked for 75 °C (110.14(C)(1)).")
                    .font(Theme.TypeRole.help)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            MenuField(title: "Construction (drawing)", selection: $construction, options: ConstructionChoice.allCases) { $0.label }
            Text("Construction is the Chapter 9 Table 5 jacket for the cross-section. It is not invented from the 60/75/90 °C ampacity columns.")
                .font(Theme.TypeRole.help)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            NumberField(title: "Ambient", unit: "°C", text: $ambient, fieldID: "ambient", onSubmit: calculate)
            NumberField(title: "Current-carrying conductors", unit: "CCC", text: $ccc, fieldID: "ccc", onSubmit: calculate)
            NumberField(title: "Parallel runs per phase", unit: "runs", text: $runs, fieldID: "runs", onSubmit: calculate)
            Toggle("Continuous load (125%)", isOn: $continuous)
            if mode == .evaluate {
                MenuField(title: "Conductor size", selection: $size, options: sizes, label: NECTables.wireLabel)
            }
            NumberField(title: "OCPD rating", unit: "A", text: $ocpd, optional: true, fieldID: "ocpd", onSubmit: calculate)
            if circuit.impliesEquipmentGround {
                Text(ocpd.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "Leave OCPD blank for a provisional Table 250.122 EGC from load/required amps. Enter the device to lock the row."
                     : "EGC uses the entered OCPD for Table 250.122.")
                    .font(Theme.TypeRole.help)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            CalculatorActionBar(
                onCalculate: calculate,
                onReset: reset,
                onExample: applyExample,
                exampleTitle: "95 A Cu, 90/75 °C, 30 °C, 3 CCC"
            )

            if let error = activeError {
                ErrorText(message: error.message)
            }

            if mode == .select, let r = session.displayedResult {
                selectionResults(r)
            }
            if mode == .evaluate, let r = evaluateSession.displayedResult {
                evaluateResults(r)
            }
        }
        .onChange(of: inputFingerprint) { _, _ in
            session.markInputsChanged()
            evaluateSession.markInputsChanged()
        }
        .onAppear(perform: applyIncomingHandoff)
        .sensoryFeedback(.success, trigger: successTick)
    }

    private var activeSessionIsStale: Bool {
        mode == .select ? session.isStale : evaluateSession.isStale
    }

    private var activeError: CalcError? {
        if mode == .select {
            return session.lastValidationError ?? session.error
        }
        return evaluateSession.lastValidationError ?? evaluateSession.error
    }

    @ViewBuilder
    private func selectionResults(_ r: ConductorSelectionResult) -> some View {
        if let readout = DeratingStackReadout(result: r.selected) {
            DeratingStack(readout: readout)
                .opacity(session.isStale ? 0.72 : 1)
        }

        if let section = conductorLayout(for: r.selected, egc: selectGround(for: r)) {
            ConductorCrossSectionDiagram(layout: section)
                .opacity(session.isStale ? 0.72 : 1)
        }

        ResultCard(copyText: copyText) {
            if r.selected.continuousLoad {
                ResultRow(label: "Load to carry after derating", value: Format.amps(r.selected.requiredUsableAmps ?? r.requiredAmpacity), emphasis: true)
                ResultRow(label: "Needed at terminals (125%)", value: Format.amps(r.requiredAmpacity))
            } else {
                ResultRow(label: "Required ampacity", value: Format.amps(r.requiredAmpacity), emphasis: true)
            }
            ResultRow(label: "Selected size", value: r.selected.label, emphasis: true, tone: Theme.good)
            ResultRow(label: "Usable ampacity", value: Format.amps(r.selected.usableTotal), tone: Theme.good)
            ResultRow(label: "Clamp that won", value: clampLabel(r.selected))
            ResultRow(label: "Base table", value: Format.amps(r.selected.baseAmpacity))
            ResultRow(label: "After ambient × CCC", value: Format.amps(r.selected.correctedAmpacity))
            ResultRow(label: "Termination cap", value: Format.amps(r.selected.terminationCap))
            if let next = r.nextLarger {
                ResultRow(label: "Next larger", value: "\(next.label) · \(Format.amps(next.usableTotal))")
            }
            if let ocpd = r.selected.recommendedOCPD {
                ResultRow(label: "Next standard OCPD", value: "\(ocpd) A", tone: Theme.muted)
            }
        }
        .opacity(session.isStale ? 0.72 : 1)

        EquipmentGroundingCard(
            recommendation: selectGround(for: r),
            countedInFill: nil
        )
        .opacity(session.isStale ? 0.72 : 1)

        warningList(r.selected.warnings)
        citationList(r.selected.citations)

        if !session.isStale {
            Button {
                ConductorHandoff.save(r.selected.seedForVoltageDrop)
                openRelated(.voltageDrop)
            } label: {
                Label("Continue with Voltage Drop", systemImage: "arrow.right.circle.fill")
                    .frame(maxWidth: .infinity, minHeight: Theme.touchTarget)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.copper)
            .accessibilityHint("Opens Voltage Drop with this conductor size, material, and load current.")

            SaveJobBar(jobName: $jobName, canSave: true) {
                jobs.save(SavedJob(
                    name: jobName,
                    toolID: .wireAmpacity,
                    inputs: [
                        "I": amps,
                        "mat": material.displayName,
                        "insul": insulation.label,
                        "term": termination.label,
                        "amb": ambient,
                        "ccc": ccc,
                        "runs": runs,
                        "cont": continuous ? "yes" : "no",
                    ],
                    outputs: [
                        "size": r.selected.label,
                        "usable": Format.amps(r.selected.usableTotal),
                        "required": Format.amps(r.requiredAmpacity),
                        "EGC": selectGround(for: r)?.copyLine ?? "",
                    ]
                ))
            }
        }
    }

    @ViewBuilder
    private func evaluateResults(_ r: AmpacityDeratingResult) -> some View {
        if let readout = DeratingStackReadout(result: r) {
            DeratingStack(readout: readout)
                .opacity(evaluateSession.isStale ? 0.72 : 1)
        }

        if let section = conductorLayout(for: r, egc: evaluateGround(for: r)) {
            ConductorCrossSectionDiagram(layout: section)
                .opacity(evaluateSession.isStale ? 0.72 : 1)
        }

        ResultCard(copyText: copyText) {
            ResultRow(label: "Usable ampacity", value: Format.amps(r.usableTotal), emphasis: true, tone: r.passesLoad == false ? Theme.bad : Theme.good)
            if r.continuousLoad, let load = r.requiredUsableAmps, let need = r.requiredAmpacity {
                ResultRow(label: "Load to carry after derating", value: Format.amps(load))
                ResultRow(
                    label: "Needed at terminals (125%)",
                    value: "\(Format.amps(need)) of \(Format.amps(r.terminationCap * Double(r.parallelRuns)))",
                    tone: need <= r.terminationCap * Double(r.parallelRuns) + 1e-9 ? Theme.foreground : Theme.bad
                )
            } else if let required = r.requiredAmpacity {
                ResultRow(label: "Required", value: Format.amps(required))
            }
            if let margin = r.marginAmps {
                ResultRow(label: "Margin", value: Format.amps(margin), tone: margin >= 0 ? Theme.good : Theme.bad)
            }
            ResultRow(label: "Clamp that won", value: clampLabel(r))
            if let next = r.nextLargerSize {
                ResultRow(label: "Next larger", value: NECTables.wireLabel(next))
            }
        }
        .opacity(evaluateSession.isStale ? 0.72 : 1)

        EquipmentGroundingCard(
            recommendation: evaluateGround(for: r),
            countedInFill: nil
        )
            .opacity(evaluateSession.isStale ? 0.72 : 1)

        warningList(r.warnings)
        citationList(r.citations)

        if !evaluateSession.isStale {
            Button {
                ConductorHandoff.save(r.seedForVoltageDrop)
                openRelated(.voltageDrop)
            } label: {
                Label("Continue with Voltage Drop", systemImage: "arrow.right.circle.fill")
                    .frame(maxWidth: .infinity, minHeight: Theme.touchTarget)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.copper)

            SaveJobBar(jobName: $jobName, canSave: true) {
                jobs.save(SavedJob(
                    name: jobName,
                    toolID: .wireAmpacity,
                    inputs: ["size": r.label, "mat": material.displayName, "I": amps],
                    outputs: [
                        "usable": Format.amps(r.usableTotal),
                        "EGC": evaluateGround(for: r)?.copyLine ?? "",
                    ]
                ))
            }
        }
    }

    @ViewBuilder
    private func warningList(_ warnings: [DesignWarning]) -> some View {
        if !warnings.isEmpty {
            ResultCard(title: "Warnings & limits") {
                ForEach(Array(warnings.enumerated()), id: \.offset) { _, warning in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(warning.provenance.displayName.uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.muted)
                        Text(warning.message)
                            .font(.caption)
                            .foregroundStyle(warning.severity == .critical ? Theme.bad : Theme.warn)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @ViewBuilder
    private func citationList(_ citations: [CodeCitation]) -> some View {
        ResultCard(title: "Code references") {
            ForEach(Array(citations.enumerated()), id: \.offset) { _, cite in
                ResultRow(label: cite.articleOrTable, value: cite.edition.displayName, tone: Theme.muted)
            }
        }
    }

    private var liveGroundPreview: EquipmentGroundingRecommendation? {
        guard circuit.impliesEquipmentGround else { return nil }
        let ocpdText = ocpd.trimmingCharacters(in: .whitespacesAndNewlines)
        if !ocpdText.isEmpty, let rating = ocpd.parsedDouble {
            return EquipmentGrounding.recommend(
                amps: rating,
                material: material,
                context: circuit,
                ampsAreOCPDRating: true
            )
        }
        guard let load = amps.parsedDouble else { return nil }
        let basis = continuous ? load * 1.25 : load
        return EquipmentGrounding.recommend(
            amps: basis,
            material: material,
            context: circuit,
            ampsAreOCPDRating: false
        )
    }

    private func selectGround(for result: ConductorSelectionResult) -> EquipmentGroundingRecommendation? {
        guard circuit.impliesEquipmentGround else { return nil }
        let ocpdText = ocpd.trimmingCharacters(in: .whitespacesAndNewlines)
        let explicit = !ocpdText.isEmpty
        let basis = explicit ? ocpd.parsedDouble : Optional(result.requiredAmpacity)
        guard let basis else { return nil }
        return EquipmentGrounding.recommend(
            amps: basis,
            material: material,
            context: circuit,
            ampsAreOCPDRating: explicit,
            ungroundedSize: result.selected.size
        )
    }

    private func evaluateGround(for result: AmpacityDeratingResult) -> EquipmentGroundingRecommendation? {
        guard circuit.impliesEquipmentGround else { return nil }
        let ocpdText = ocpd.trimmingCharacters(in: .whitespacesAndNewlines)
        let explicit = !ocpdText.isEmpty
        let basis = explicit ? ocpd.parsedDouble : result.requiredAmpacity
        guard let basis else { return nil }
        return EquipmentGrounding.recommend(
            amps: basis,
            material: material,
            context: circuit,
            ampsAreOCPDRating: explicit,
            ungroundedSize: result.size
        )
    }

    private func calculate() {
        if mode == .select {
            session.calculate {
                let cccCount = try WholeCount.parse(ccc.parsedDouble ?? .nan, name: "Current-carrying conductor count")
                let runCount = try WholeCount.parse(runs.parsedDouble ?? .nan, name: "Parallel runs")
                return try WireAmpacity.selectConductor(
                    loadAmps: amps.parsedDouble ?? .nan,
                    material: material,
                    insulation: insulation.column,
                    termination: termination.column,
                    ambientC: ambient.parsedDouble ?? .nan,
                    currentCarryingCount: cccCount,
                    parallelRuns: runCount,
                    continuousLoad: continuous
                )
            }
            if session.displayedResult != nil, !session.isStale, !reduceMotion { successTick += 1 }
        } else {
            evaluateSession.calculate {
                let cccCount = try WholeCount.parse(ccc.parsedDouble ?? .nan, name: "Current-carrying conductor count")
                let runCount = try WholeCount.parse(runs.parsedDouble ?? .nan, name: "Parallel runs")
                return try WireAmpacity.evaluate(AmpacityDeratingInput(
                    size: size,
                    material: material,
                    insulation: insulation.column,
                    termination: termination.column,
                    ambientC: ambient.parsedDouble ?? .nan,
                    currentCarryingCount: cccCount,
                    parallelRuns: runCount,
                    continuousLoad: continuous,
                    loadAmps: amps.parsedDouble,
                    ocpdAmps: ocpd.trimmingCharacters(in: .whitespaces).isEmpty ? nil : ocpd.parsedDouble
                ))
            }
            if evaluateSession.displayedResult != nil, !evaluateSession.isStale, !reduceMotion { successTick += 1 }
        }
    }

    private func reset() {
        amps = ""
        circuit = .none
        ambient = "30"
        ccc = "3"
        runs = "1"
        continuous = false
        ocpd = ""
        session.reset()
        evaluateSession.reset()
        importedBanner = nil
    }

    private func applyExample() {
        mode = .select
        amps = "95"
        material = .copper
        circuit = .threePhase
        insulation = .c90
        termination = .c75
        ambient = "30"
        ccc = "3"
        runs = "1"
        continuous = false
        session.prepareForNewInputs()
        evaluateSession.prepareForNewInputs()
    }

    private func applyIncomingHandoff() {
        guard let seed = ConductorHandoff.consume() else { return }
        amps = Format.number(seed.loadAmps, digits: 2)
        material = seed.material
        size = seed.size
        if let insul = seed.insulationCelsius, let choice = TempChoice(rawValue: "\(insul)") {
            insulation = choice
        }
        if let term = seed.terminationCelsius, let choice = TempChoice(rawValue: "\(term)") {
            termination = choice
        }
        runs = "\(seed.parallelRuns)"
        importedBanner = "Imported from \(seed.sourceSummary). Edit freely, then Calculate."
        session.prepareForNewInputs()
        evaluateSession.prepareForNewInputs()
    }

    private func conductorLayout(
        for result: AmpacityDeratingResult,
        egc: EquipmentGroundingRecommendation?
    ) -> AmpacityConductorLayout? {
        guard let phase = ConductorGeometryModel.resolve(
            size: result.size,
            material: result.material,
            construction: construction.profile
        ) else { return nil }
        let egcGeometry: ConductorGeometry?
        if let egc {
            egcGeometry = ConductorGeometryModel.resolve(
                size: egc.size,
                material: egc.material,
                construction: construction.profile
            )
        } else {
            egcGeometry = nil
        }
        return AmpacityConductorLayout.make(
            phase: phase,
            egc: egcGeometry,
            parallelRuns: result.parallelRuns,
            usableAmps: result.usableTotal,
            requiredAmps: result.requiredUsableAmps,
            ambientC: result.ambientC,
            ccc: result.currentCarryingCount,
            limitedByTermination: result.limitedByTermination
        )
    }

    private func clampLabel(_ result: AmpacityDeratingResult) -> String {
        result.limitedByTermination ? "Termination (110.14(C))" : "Ambient × CCC"
    }

    private var substituted: String? {
        if mode == .select, let r = session.displayedResult {
            return "Required \(Format.amps(r.selected.requiredUsableAmps ?? r.requiredAmpacity)) → \(r.selected.label) usable \(Format.amps(r.selected.usableTotal))"
        }
        if mode == .evaluate, let r = evaluateSession.displayedResult {
            return "\(r.label) usable \(Format.amps(r.usableTotal)) after ambient × CCC and termination cap"
        }
        return nil
    }

    private var sticky: String? {
        if mode == .select, let r = session.displayedResult {
            if let egc = selectGround(for: r) {
                let provisional = egc.isProvisionalOCPDBasis ? " provisional" : ""
                return "\(r.selected.label)  ·  \(Format.amps(r.selected.usableTotal))  ·  EGC \(egc.label)\(provisional)"
            }
            return "\(r.selected.label)  ·  \(Format.amps(r.selected.usableTotal))"
        }
        if mode == .evaluate, let r = evaluateSession.displayedResult {
            if let egc = evaluateGround(for: r) {
                let provisional = egc.isProvisionalOCPDBasis ? " provisional" : ""
                return "\(r.label)  ·  \(Format.amps(r.usableTotal))  ·  EGC \(egc.label)\(provisional)"
            }
            return "\(r.label)  ·  \(Format.amps(r.usableTotal))"
        }
        return nil
    }

    private var copyText: String? { sticky }
}
