import SwiftUI
import BeckifyMath

/// Personal checklists contain only tool IDs. Opening a step never marks it
/// complete or changes a calculator's saved inputs.
struct ToolKit: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var tools: [ToolID] = []
    var done: Set<ToolID> = []

    static func starters(_ area: ToolHomeArea) -> [ToolKit] {
        switch area {
        case .field:
            return [
                ToolKit(name: L("Plan a wire run"), tools: [.wireAmpacity, .voltageDrop, .conduitFill, .conductorCost]),
                ToolKit(name: L("Check a motor"), tools: [.motorNameplateOCR, .motorNameplate, .motorFLA, .motorSpeed]),
                ToolKit(name: L("Document a panel"), tools: [.panelDirectory, .loadWorksheet, .cableSchedule]),
                ToolKit(name: L("Check connectivity"), tools: [.wifiStatus, .cellularStatus, .deviceHealth])
            ]
        case .toolkit:
            return [
                ToolKit(name: L("Build a circuit"), tools: [.ohmsLaw, .resistorColor, .voltageDivider, .electronicsLab]),
                ToolKit(name: L("Plan an e-bike"), tools: [.eBikeTorqueRPM, .eBikeSprocket, .eBikePackDesigner, .eBikeRange]),
                ToolKit(name: L("Explore a signal"), tools: [.frequencyWave, .reactance, .noiseSNR, .adcDac])
            ]
        }
    }
}

extension ToolKit {
    /// A tool this version no longer has drops out of the kit instead of
    /// making the kit unreadable.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        tools = try values.decode([String].self, forKey: .tools).compactMap(ToolID.init(rawValue:))
        done = Set(try values.decode([String].self, forKey: .done).compactMap(ToolID.init(rawValue:)))
    }
}

struct KitRoute: Hashable { let id: UUID }

@MainActor final class ToolKits: ObservableObject {
    @Published private(set) var saved: [ToolKit]
    private let key = "com.beckify.toolbox.kits.v1"
    init() {
        guard let data = UserDefaults.standard.data(forKey: key) else {
            saved = []
            return
        }
        saved = SalvagedList<ToolKit>(data: data).items
    }

    func update(_ kit: ToolKit) {
        var next = saved.filter { $0.id != kit.id }
        next.insert(kit, at: 0)
        persist(next)
    }

    func delete(_ id: UUID) { persist(saved.filter { $0.id != id }) }

    private func persist(_ kits: [ToolKit]) {
        guard let data = try? JSONEncoder().encode(kits) else { return }
        UserDefaults.standard.set(data, forKey: key)
        saved = kits
    }
}

struct KitsHome: View {
    @ObservedObject var kits: ToolKits
    let area: ToolHomeArea
    let open: (KitRoute) -> Void
    @State private var draft: ToolKit?
    private static let field = ToolKit.starters(.field)
    private static let bench = ToolKit.starters(.toolkit)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Tool kits").font(.headline)
                Spacer()
                Button { draft = ToolKit() } label: {
                    Label("New kit", systemImage: "plus")
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }.accessibilityIdentifier("newKit")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(kits.saved) { kit in
                        Button { open(KitRoute(id: kit.id)) } label: {
                            card(kit, saved: true)
                        }.accessibilityIdentifier("kit.saved")
                    }
                    ForEach(area == .field ? Self.field : Self.bench) { kit in
                        Button { draft = kit } label: {
                            card(kit, saved: false)
                        }.accessibilityIdentifier("kit.template." + (kit.tools.first?.rawValue ?? ""))
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .sheet(item: $draft) { kit in
            KitEditor(kit: kit) { saved in
                kits.update(saved)
                open(KitRoute(id: saved.id))
            }
        }
    }

    private func card(_ kit: ToolKit, saved: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(kit.tools.prefix(4)) { id in
                    IconWell(toolID: id, size: 28).accessibilityHidden(true)
                }
                Spacer()
                Image(systemName: saved ? "chevron.right" : "plus.circle")
                    .foregroundStyle(.white.opacity(0.85))
            }
            Text(kit.name).font(.headline).fixedSize(horizontal: false, vertical: true)
            Group {
                if saved {
                    Text("\(kit.done.count) of \(kit.tools.count) complete")
                } else {
                    Text("Template · \(kit.tools.count) tools")
                }
            }.font(.caption).foregroundStyle(.white.opacity(0.85))
        }
        .foregroundStyle(.white)
        .padding(14)
        .frame(width: 228, alignment: .leading)
        .background(Theme.instrumentPanel, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

struct KitDetail: View {
    @ObservedObject var kits: ToolKits
    let route: KitRoute
    @State private var draft: ToolKit?
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let kit = kits.saved.first(where: { $0.id == route.id }) {
            List {
                Section {
                    ProgressView(value: Double(kit.done.count), total: Double(kit.tools.count)) {
                        Text("\(kit.done.count) of \(kit.tools.count) complete").font(.headline)
                    }.padding(.vertical, 8)
                    ForEach(kit.tools) { id in
                        HStack {
                            Button {
                                var next = kit
                                if !next.done.insert(id).inserted { next.done.remove(id) }
                                kits.update(next)
                            } label: {
                                Image(systemName: kit.done.contains(id) ? "checkmark.circle.fill" : "circle")
                                    .font(.title2)
                                    .foregroundStyle(kit.done.contains(id) ? Theme.accent : Theme.muted)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(kit.done.contains(id) ? "Mark incomplete" : "Mark complete")
                            .accessibilityValue(L(ToolboxCatalog.tool(id).title))
                            .accessibilityIdentifier("step." + id.rawValue)
                            NavigationLink(value: id) {
                                HStack {
                                    IconWell(toolID: id, size: 36)
                                    Text(L(ToolboxCatalog.tool(id).title)).font(.body.weight(.medium))
                                }
                            }
                        }
                    }
                } footer: {
                    Text("Tap a tool to open it. Check off steps as you finish. Progress stays on this device.")
                }
                if !kit.done.isEmpty {
                    Button("Reset progress") {
                        var next = kit
                        next.done = []
                        kits.update(next)
                    }
                }
                Button("Delete kit", role: .destructive) { confirmDelete = true }
                    .confirmationDialog("Delete this kit?", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Delete kit", role: .destructive) {
                            dismiss()
                            kits.delete(kit.id)
                        }
                    } message: { Text("Saved jobs and favorites will stay on this device.") }
            }
            .navigationTitle(kit.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Edit") { draft = kit } }
            .sheet(item: $draft) { KitEditor(kit: $0, save: kits.update) }
        }
    }
}

private struct KitEditor: View {
    @State var kit: ToolKit
    let save: (ToolKit) -> Void
    @State private var search = ""
    @Environment(\.dismiss) private var dismiss
    private var name: String { kit.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                Section("Kit name") { TextField("Name your kit", text: $kit.name) }
                if !kit.tools.isEmpty {
                    Section("Selected tools") {
                        ForEach(kit.tools) { id in
                            Button { kit.tools.removeAll { $0 == id } } label: {
                                Label(L(ToolboxCatalog.tool(id).title), systemImage: "minus.circle")
                            }
                            .accessibilityHint("Remove from kit")
                        }
                        .onMove { kit.tools.move(fromOffsets: $0, toOffset: $1) }
                    }
                }
                Section("Add tools") {
                    TextField("Find a tool", text: $search)
                        .autocorrectionDisabled()
                    let available = ToolboxCatalog.matching(search).filter { !kit.tools.contains($0.id) }
                    if available.isEmpty { Text("No matching tools").foregroundStyle(.secondary) }
                    ForEach(available) { tool in
                        Button { kit.tools.append(tool.id) } label: {
                            Label(L(tool.title), systemImage: "plus.circle")
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Edit kit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        kit.name = name
                        kit.done.formIntersection(kit.tools)
                        dismiss()
                        save(kit)
                    }
                    .disabled(name.isEmpty || kit.tools.isEmpty)
                    .accessibilityIdentifier("kit.save")
                }
            }
        }
    }
}

/// Turns a parsed sentence into the exact fields one tool will be filled with,
/// so the card can show them before anything changes.
struct QuickStart {
    struct Field: Hashable { let label: String; let shown: String; let key: String; let value: String }
    let tool: ToolID
    var fields: [Field] = []
    var toggles: [String: Bool] = [:]
    var strings: [String: String] = [:]
    var notes: [String] = []

    init?(_ entry: QuickEntry) {
        let defaults = UserDefaults.standard
        let code = ElectricalCode(rawValue: defaults.string(forKey: ToolboxPreferenceKey.electricalCode) ?? "") ?? .nec
        let units = PreferredUnitSystem(rawValue: defaults.string(forKey: ToolboxPreferenceKey.preferredUnits) ?? "") ?? .followCode
        var unused = entry.ignored
        func add(_ label: String, _ quantity: QuickEntry.Quantity, _ unit: String, _ key: String) {
            guard let value = entry.values[quantity] else { return }
            fields.append(Field(label: label, shown: "\(value) \(unit)", key: key, value: value))
        }
        switch entry.kind {
        case .voltageDrop:
            tool = .voltageDrop
            let asnzs = code == .asnzs
            add("Voltage", .volts, "V", asnzs ? "asnzsVoltage" : "voltage")
            add("Current", .amps, "A", asnzs ? "asnzsCurrent" : "current")
            let metres = units.lengthUnit(for: code) == .metres
            add("Length", metres ? .metres : .feet, metres ? "m" : "ft", asnzs ? "asnzsLength" : "length")
            // A length in the other unit is never converted silently.
            if let other = entry.values[metres ? .feet : .metres] {
                unused.append("\(other) \(metres ? "ft" : "m") (your length unit is \(metres ? "m" : "ft"))")
            }
            if let system = entry.system, !asnzs {
                strings["system"] = system.rawValue
                fields.append(Field(label: "System", shown: system.displayName, key: "system", value: system.rawValue))
            }
        case .wireAmpacity:
            tool = .wireAmpacity
            add("Load", .amps, "A", "amps")
            strings["mode"] = "Select size"
        case .motorFLA:
            tool = .motorFLA
            let three = entry.system.map { $0 == .threePhase }
                ?? (defaults.object(forKey: ToolInputStore.key(.motorFLA, "threePhase")) as? Bool ?? true)
            let table = three ? MotorFLA.table430_250 : MotorFLA.table430_248
            if let hp = entry.values[.horsepower] {
                if table.contains(where: { $0.horsepower == hp }) {
                    add("Motor", .horsepower, "HP", "hp")
                } else {
                    unused.append("\(hp) HP (not in the table)")
                }
            }
            add("Voltage", .volts, "V", "systemVolts")
            toggles["threePhase"] = three
            fields.append(Field(label: "Phase", shown: three ? "3Ø" : "1Ø", key: "", value: ""))
        case .ohmsLaw:
            tool = .ohmsLaw
            add("Voltage", .volts, "V", "voltage")
            add("Current", .amps, "A", "current")
            add("Resistance", .ohms, "Ω", "resistance")
            // The solver needs the unknown left blank.
            for key in ["voltage", "current", "resistance"] where !fields.contains(where: { $0.key == key }) {
                strings[key] = ""
            }
        }
        if fields.allSatisfy({ $0.key.isEmpty }) { return nil }
        if !unused.isEmpty { notes.append("Not used: " + unused.joined(separator: ", ")) }
    }

    func apply(defaults: UserDefaults = .standard) {
        for field in fields where !field.key.isEmpty {
            defaults.set(field.value, forKey: ToolInputStore.key(tool, field.key))
        }
        for (key, value) in strings { defaults.set(value, forKey: ToolInputStore.key(tool, key)) }
        for (key, value) in toggles { defaults.set(value, forKey: ToolInputStore.key(tool, key)) }
    }
}

struct QuickStartCard: View {
    let start: QuickStart
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    IconWell(toolID: start.tool, size: 36).accessibilityHidden(true)
                    Text("Fill in \(L(ToolboxCatalog.tool(start.tool).title))").font(.headline)
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill").font(.title2)
                }
                ForEach(start.fields, id: \.self) { field in
                    HStack {
                        Text(L(field.label)).opacity(0.8)
                        Spacer()
                        Text(field.shown).bold().monospacedDigit()
                    }.font(.subheadline)
                }
                ForEach(start.notes, id: \.self) { Text($0).font(.caption) }
                Text("Other fields keep your last values. Check them, then Calculate.")
                    .font(.caption).opacity(0.85)
            }
            .foregroundStyle(.white)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.instrumentPanel, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("quickStart")
    }
}
