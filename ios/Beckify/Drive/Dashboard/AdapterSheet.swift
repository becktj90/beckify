import BeckifyMath
import SwiftUI
import UIKit

/// Vehicle profile, planning inputs, and BLE adapter scan. Same behavior as
/// the first Drive screen; moved here when the dashboard replaced it.
struct DriveAdapterSheet: View {
    @ObservedObject var session: OBDBluetoothSession
    @Environment(\.dismiss) private var dismiss
    @State private var showUnlikely = false

    var body: some View {
        NavigationStack {
            ZStack {
                DriveTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        profilePicker
                        if session.profile.dashboardLayout != .powertrain {
                            planning
                        }
                        scanHeader
                        adapterList
                        TroubleCodesSection(check: troubleCheck, canAsk: session.canCheckTroubleCodes) {
                            session.checkTroubleCodes()
                        }
                        if session.bluetoothDenied {
                            Button("Open Settings") {
                                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                                UIApplication.shared.open(url)
                            }
                            .foregroundStyle(DriveTheme.accent)
                        }
                        Text("Bluetooth LE only. This is not an MFi or classic Bluetooth pairing. Vehicle data stays on this device.")
                            .font(.footnote)
                            .foregroundStyle(DriveTheme.muted)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Adapter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear { session.activate() }
    }

    private var troubleCheck: OBDBluetoothSession.TroubleCheck {
        #if DEBUG
        // `-BeckifyDriveTroubleSample 43020302 0128` shows a reply without a car.
        if let sample = UserDefaults.standard.string(forKey: "BeckifyDriveTroubleSample") {
            return .answered(stored: TroubleCodes.decode(reply: sample, request: "03", bus: .can), pending: [])
        }
        #endif
        return session.troubleCheck
    }

    private var profilePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Vehicle")
                .driveSectionLabel()
            Picker("Vehicle", selection: Binding(
                get: { session.carIsChosen ? session.profile : nil },
                set: { if let profile = $0 { session.select(profile: profile) } }
            )) {
                if !session.carIsChosen {
                    Text("Choose your car").tag(VehicleProfile?.none)
                }
                ForEach(VehicleProfile.allCases, id: \.self) { profile in
                    Text(profile.title).tag(VehicleProfile?.some(profile))
                }
            }
            // Four profiles do not fit a segmented control on an iPhone SE.
            .pickerStyle(.menu)
            .tint(DriveTheme.accent)
            Text(session.profile.summary)
                .font(.footnote)
                .foregroundStyle(DriveTheme.muted)
            if let facts = session.profile.facts {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Engines: \(facts.engines.joined(separator: ", "))")
                    Text("Factory tire sizes vary by trim: \(facts.tireSizes.joined(separator: ", "))")
                    Text(facts.note)
                }
                .font(.caption)
                .foregroundStyle(DriveTheme.muted)
            }
        }
    }

    private var planning: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Planning range")
                .driveSectionLabel()
            if !session.profile.nominalPackChoicesKWh.isEmpty {
                HStack {
                    ForEach(session.profile.nominalPackChoicesKWh, id: \.self) { kWh in
                        Button("\(Int(kWh)) kWh nominal") {
                            session.packKWhText = String(Int(kWh))
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(DriveTheme.elevated, in: Capsule())
                        .foregroundStyle(DriveTheme.text)
                    }
                }
            }
            labeledField("Pack energy kWh", text: $session.packKWhText, prompt: "Assumed, not measured")
            labeledField("Wh per mile", text: $session.whPerMileText, prompt: "Your figure, not EPA")
            Text("Range appears only when displayed SoC is actually read and both numbers are filled in. It is labeled planning.")
                .font(.caption)
                .foregroundStyle(DriveTheme.muted)
        }
    }

    private func labeledField(_ title: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(DriveTheme.muted)
            TextField(prompt, text: text)
                .keyboardType(.decimalPad)
                .textFieldStyle(.plain)
                .padding(12)
                .background(DriveTheme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(DriveTheme.text)
        }
    }

    private var scanHeader: some View {
        HStack {
            Button(session.isScanning ? "Stop scan" : "Scan") {
                if session.isScanning { session.stopScan() } else { session.startScan() }
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(DriveTheme.background)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(DriveTheme.accent, in: Capsule())
            Spacer()
            Button("Disconnect") {
                session.disconnect()
            }
            .foregroundStyle(DriveTheme.muted)
            .disabled(session.carPlayLink == "No adapter")
        }
    }

    private var visibleAdapters: [DriveAdapter] {
        let likely = session.adapters.filter(\.likely)
        if showUnlikely || likely.isEmpty { return session.adapters }
        return likely
    }

    private var adapterList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Show other nearby devices", isOn: $showUnlikely)
                .font(.footnote)
                .tint(DriveTheme.accent)
                .foregroundStyle(DriveTheme.muted)
            if visibleAdapters.isEmpty {
                Text("No adapters yet. Common names are VEEPEAK, VLINK, OBDII, and CARISTA.")
                    .font(.footnote)
                    .foregroundStyle(DriveTheme.muted)
            }
            ForEach(visibleAdapters) { adapter in
                Button {
                    session.connect(id: adapter.id)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(adapter.name)
                                .foregroundStyle(DriveTheme.text)
                            Text(adapter.likely ? "Likely OBD · \(adapter.rssi) dBm" : "Other BLE · \(adapter.rssi) dBm")
                                .font(.caption)
                                .foregroundStyle(DriveTheme.muted)
                        }
                        Spacer()
                        Image(systemName: "link")
                            .foregroundStyle(DriveTheme.accent)
                    }
                    .padding(12)
                    .driveCard(cornerRadius: 14)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Asks the car for its fault codes and says what they mean.
private struct TroubleCodesSection: View {
    let check: OBDBluetoothSession.TroubleCheck
    let canAsk: Bool
    let ask: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Trouble codes")
                .driveSectionLabel()
            Button(action: ask) {
                Label(check == .asking ? "Asking the car…" : "Check for trouble codes", systemImage: "wrench.and.screwdriver")
                    .frame(minHeight: 44)
            }
            .foregroundStyle(canAsk ? DriveTheme.accent : DriveTheme.muted)
            .disabled(!canAsk)
            if case .answered(let stored, let pending) = check {
                answer(stored, none: "No stored codes", unclear: "The car didn't answer clearly, so there may still be codes. Try again with the ignition on.")
                // A pending code that is also stored needs no second mention.
                let new = pending.map { $0.filter { !(stored ?? []).contains($0) } }
                if let new, !new.isEmpty {
                    Text("Seen once, not confirmed yet").font(.subheadline.weight(.semibold)).foregroundStyle(DriveTheme.text)
                    list(new)
                } else if stored != nil, pending == nil {
                    Text("It didn't say whether any others are waiting to be confirmed.")
                        .font(.caption)
                        .foregroundStyle(DriveTheme.muted)
                }
            }
            Text("Asks the car only when you tap, and never clears a code. The meanings are general; a mechanic can find the cause.")
                .font(.caption)
                .foregroundStyle(DriveTheme.muted)
        }
    }

    @ViewBuilder
    private func answer(_ codes: [String]?, none: String, unclear: String) -> some View {
        if let codes, !codes.isEmpty {
            list(codes)
        } else {
            Text(codes == nil ? unclear : none)
                .font(.subheadline)
                .foregroundStyle(DriveTheme.text)
        }
    }

    private func list(_ codes: [String]) -> some View {
        ForEach(TroubleCodes.sorted(codes)) { item in
            VStack(alignment: .leading, spacing: 4) {
                Text(item.code).font(.caption.weight(.semibold).monospaced()).foregroundStyle(DriveTheme.muted)
                Text(item.meaning).font(.subheadline.weight(.semibold)).foregroundStyle(DriveTheme.text)
                Label(item.urgency.advice, systemImage: item.urgency == .now ? "exclamationmark.triangle.fill" : "info.circle")
                    .font(.caption)
                    .foregroundStyle(item.urgency == .now ? DriveTheme.warning : DriveTheme.muted)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DriveTheme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }
}
