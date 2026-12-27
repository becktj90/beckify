import BeckifyMath
import SwiftUI

/// Choosing the live readings shown over the map. Each row shows its value
/// now, so a driver can see what their car actually sends before picking it.
struct MapReadingsSheet: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var preferences: DashboardPreferences
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let input = CarPlayCopySource.tileInputs(from: model)
        let chosen = preferences.mapReadings.chosen ?? []
        NavigationStack {
            List {
                Section {
                    Toggle("Choose for me", isOn: Binding(
                        get: { preferences.mapReadings.chosen == nil },
                        set: { automatic in
                            if automatic {
                                preferences.mapReadings.useAutomatic()
                            } else {
                                preferences.mapReadings = MapReadings(saved: Self.starting(for: model.layout))
                            }
                        }
                    ))
                    .tint(DriveTheme.accent)
                } footer: {
                    Text("Beckify shows what suits your car and adapter. Turn this off to pick your own.")
                }
                .listRowBackground(DriveTheme.surface)

                if preferences.mapReadings.chosen != nil {
                    Section {
                        ForEach(chosen, id: \.self) { row($0, input: input, isChosen: true) }
                            .onMove { preferences.mapReadings.move(from: $0, to: $1) }
                    } header: {
                        Text("On the map · \(chosen.count) of \(MapReadings.limit)")
                    } footer: {
                        Text("Speed is always shown. Touch and hold a reading to move it.")
                    }
                    .listRowBackground(DriveTheme.elevated)

                    Section {
                        ForEach(MapReadings.offered(for: model.layout).filter { !chosen.contains($0) }, id: \.self) {
                            row($0, input: input, isChosen: false)
                        }
                    } header: {
                        Text("More readings")
                    } footer: {
                        Text("A dash means there is no reading right now.")
                    }
                    .listRowBackground(DriveTheme.surface)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(DriveTheme.background)
            .navigationTitle("Map readings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark) // Part of the always-dark map surface.
    }

    /// Start from readings most drivers want rather than an empty strip.
    private static func starting(for layout: DriveLayout) -> String {
        let kinds: [DriveCarPlayTile.Kind] = layout == .powertrain ? [.fuel, .range, .trip] : [.charge, .range, .trip]
        return kinds.map(\.rawValue).joined(separator: ",")
    }

    private func row(_ kind: DriveCarPlayTile.Kind, input: DriveCarPlayTileInputs, isChosen: Bool) -> some View {
        let tile = MapReadings.tile(kind, input, units: preferences.units)
        let isDisabled = !isChosen && preferences.mapReadings.isFull
        return Button {
            preferences.mapReadings.toggle(kind)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isChosen ? "minus.circle.fill" : "plus.circle.fill")
                    .foregroundStyle(isChosen ? DriveTheme.muted : DriveTheme.accent)
                Label(tile.title, systemImage: tile.symbol).foregroundStyle(DriveTheme.text)
                Spacer()
                Text([tile.value, tile.unit].filter { !$0.isEmpty }.joined(separator: " "))
                    .monospacedDigit()
                    .foregroundStyle(DriveTheme.muted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.45 : 1)
        .accessibilityHint(isChosen ? "Removes it from the map" : "Adds it to the map")
    }
}
