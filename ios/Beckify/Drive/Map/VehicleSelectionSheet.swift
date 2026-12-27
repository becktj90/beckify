import BeckifyMath
import SwiftUI

/// General vehicle selection: the catalog of CarPlay-capable vehicles
/// grouped by powertrain, plus a custom entry for anything not listed.
/// Selecting a vehicle switches the OBD telemetry profile and the
/// planning parameters (battery / consumption / charging for EVs, tank /
/// economy for fuel cars) together, everywhere the vehicle context is
/// used — map, dashboard, and CarPlay planning all read the same model.
///
/// Tesla is not in the catalog: Tesla does not support CarPlay. A Tesla
/// can still be driven phone-only via the GPS-only profile in the
/// adapter sheet.
struct VehicleSelectionSheet: View {
    @ObservedObject var dashboard: DashboardModel
    @ObservedObject var store: VehicleSelectionStore
    /// The map is always dark. Drive follows the phone, and a black sheet over a light screen looks like another app.
    var overMap = false
    @Environment(\.dismiss) private var dismiss
    @State private var showingCustomForm = false

    var body: some View {
        NavigationStack {
            List {
                if !dashboard.carIsChosen {
                    Section {
                        Text("Beckify uses your car's published figures for range, energy use and the most efficient route. You can change it any time.")
                            .font(.subheadline)
                            .foregroundStyle(DriveTheme.muted)
                            .listRowBackground(Color.clear)
                    }
                }
                ForEach(VehiclePowertrain.allCases, id: \.self) { powertrain in
                    Section(powertrain.title) {
                        ForEach(VehicleCatalog.vehicles(for: powertrain)) { vehicle in
                            vehicleRow(vehicle)
                        }
                    }
                }
                Section {
                    Button {
                        showingCustomForm = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(customRowTitle)
                                    .foregroundStyle(DriveTheme.text)
                                Text(customRowDetail)
                                    .font(.caption)
                                    .foregroundStyle(DriveTheme.muted)
                            }
                            Spacer()
                            if isCustomSelected {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(DriveTheme.accent)
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(DriveTheme.muted)
                            }
                        }
                    }
                } header: {
                    Text("Not listed?")
                } footer: {
                    Text("Tesla isn't listed: Tesla doesn't support CarPlay, so no Tesla is part of the CarPlay vehicle catalog. A Tesla can still be used phone-only with the GPS-only profile in the adapter sheet. Catalog figures are published EPA / manufacturer planning defaults — your own typed figures always win.")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(DriveTheme.background)
            .navigationTitle("Choose your car")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(dashboard.carIsChosen ? "Cancel" : "Not now") { dismiss() }
                }
            }
            .sheet(isPresented: $showingCustomForm) {
                CustomVehicleForm(existing: customVehicle) { vehicle in
                    apply(.custom(vehicle))
                }
            }
        }
        .presentationDetents([.large])
        .preferredColorScheme(overMap ? .dark : nil)
    }

    private func vehicleRow(_ vehicle: CatalogVehicle) -> some View {
        let isSelected = store.selection == .catalog(id: vehicle.id)
        return Button {
            apply(.catalog(id: vehicle.id))
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(vehicle.displayName)
                        .foregroundStyle(DriveTheme.text)
                    Text("\(vehicle.years) · \(vehicle.detailLine)")
                        .font(.caption)
                        .foregroundStyle(DriveTheme.muted)
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(DriveTheme.accent)
                }
            }
        }
        .listRowBackground(isSelected ? DriveTheme.elevated : DriveTheme.surface)
    }

    private var customVehicle: CustomVehicle? {
        if case .custom(let vehicle) = store.selection { return vehicle }
        return nil
    }

    private var isCustomSelected: Bool { customVehicle != nil }

    private var customRowTitle: String {
        customVehicle?.name ?? "Custom vehicle…"
    }

    private var customRowDetail: String {
        customVehicle?.detailLine ?? "Enter any car's key figures yourself"
    }

    private func apply(_ selection: VehicleSelection) {
        dashboard.choose(selection)
        dismiss()
    }
}

/// Asks a new user for their car the first time they open Drive or Map. After
/// that the screens keep a button for it instead of asking again.
enum VehiclePrompt {
    private static let askedKey = "beckify.drive.askedForCar"

    @MainActor static func askOnce(_ dashboard: DashboardModel, show: () -> Void) {
        guard !dashboard.carIsChosen, !UserDefaults.standard.bool(forKey: askedKey) else { return }
        UserDefaults.standard.set(true, forKey: askedKey)
        show()
    }
}

/// The custom-entry form: name, powertrain, and the figures that
/// powertrain plans with. Electric side for EVs, both sides for plug-in
/// hybrids, fuel side for hybrids and gasoline cars.
private struct CustomVehicleForm: View {
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var powertrain: VehiclePowertrain
    @State private var kWhText: String
    @State private var whPerMileText: String
    @State private var tankText: String
    @State private var mpgText: String
    @State private var chargeKWText: String

    private let onSave: (CustomVehicle) -> Void

    init(existing: CustomVehicle?, onSave: @escaping (CustomVehicle) -> Void) {
        self.onSave = onSave
        _name = State(initialValue: existing?.name ?? "")
        _powertrain = State(initialValue: existing?.powertrain ?? .ev)
        _kWhText = State(initialValue: existing?.usableKWh.map(Self.format) ?? "")
        _whPerMileText = State(initialValue: existing?.whPerMile.map(Self.format) ?? "")
        _tankText = State(initialValue: existing?.tankGallons.map(Self.format) ?? "")
        _mpgText = State(initialValue: existing?.mpgCombined.map(Self.format) ?? "")
        _chargeKWText = State(initialValue: existing?.maxChargeKW.map(Self.format) ?? "")
    }

    private static func format(_ value: Double) -> String {
        CatalogVehicle.trimmed(value)
    }

    private func parse(_ text: String, max: Double) -> Double? {
        let value = Double(text.trimmingCharacters(in: .whitespaces))
        return value.flatMap { $0.isFinite && $0 > 0 && $0 <= max ? $0 : nil }
    }

    private var isValid: Bool {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        switch powertrain {
        case .ev:
            return parse(kWhText, max: 200) != nil && parse(whPerMileText, max: 2_000) != nil
        case .plugInHybrid:
            let electric = parse(kWhText, max: 200) != nil && parse(whPerMileText, max: 2_000) != nil
            let fuel = parse(tankText, max: 80) != nil && parse(mpgText, max: 200) != nil
            return electric || fuel
        case .hybrid, .gasoline:
            return parse(tankText, max: 80) != nil && parse(mpgText, max: 200) != nil
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (e.g. Ford F-150 Lightning)", text: $name)
                    Picker("Powertrain", selection: $powertrain) {
                        ForEach(VehiclePowertrain.allCases, id: \.self) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                }
                if powertrain.hasTractionBattery {
                    Section("Electric") {
                        field("Usable battery (kWh)", text: $kWhText)
                        field("Consumption (Wh per mile)", text: $whPerMileText)
                        field("Peak charge rate (kW, optional)", text: $chargeKWText)
                    }
                }
                if powertrain.hasFuelTank {
                    Section("Fuel") {
                        field("Tank size (gallons)", text: $tankText)
                        field("Economy (mpg combined)", text: $mpgText)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(DriveTheme.background)
            .navigationTitle("Custom vehicle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(CustomVehicle(
                            name: name.trimmingCharacters(in: .whitespaces),
                            powertrain: powertrain,
                            usableKWh: powertrain.hasTractionBattery ? parse(kWhText, max: 200) : nil,
                            whPerMile: powertrain.hasTractionBattery ? parse(whPerMileText, max: 2_000) : nil,
                            tankGallons: powertrain.hasFuelTank ? parse(tankText, max: 80) : nil,
                            mpgCombined: powertrain.hasFuelTank ? parse(mpgText, max: 200) : nil,
                            maxChargeKW: powertrain.hasTractionBattery ? parse(chargeKWText, max: 500) : nil
                        ))
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
        }
    }
}
