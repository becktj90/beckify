import BeckifyMath
import MapKit
import SwiftUI

/// Destination search: a query field over MKLocalSearchCompleter results.
/// Tapping a result resolves it to a place and starts routing; the sheet
/// dismisses itself through the model. Home, Work and saved places sit above
/// the recent ones, and the same search sets Home and Work.
struct MapSearchSheet: View {
    @ObservedObject var model: DriveMapModel
    @Environment(\.dismiss) private var dismiss
    @State private var speechAccess = PlaceListener.isSupported ? PlaceListener.access : .allowed

    var body: some View {
        NavigationStack {
            List {
                if model.searchQuery.isEmpty, model.savingAs == nil {
                    savedPlaces
                    if speechAccess != .allowed { speechRow }
                    if !recentPlaces.isEmpty { recents }
                } else if model.completions.isEmpty {
                    ContentUnavailableView(
                        model.searchQuery.isEmpty ? "Search for the address" : "No matches",
                        systemImage: "magnifyingglass",
                        description: Text(model.searchQuery.isEmpty
                            ? "Then tap it to save it."
                            : "Nothing nearby matches that search.")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(model.completions, id: \.self) { completion in
                        Button {
                            let isSaving = model.savingAs != nil
                            model.choose(completion: completion)
                            if !isSaving { dismiss() }
                        } label: {
                            label(completion.title, completion.subtitle)
                        }
                        .listRowBackground(DriveTheme.surface)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(DriveTheme.background)
            .navigationTitle(model.savingAs.map { "Set \($0.rawValue)" } ?? "Where to?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if model.savingAs == nil {
                            dismiss()
                        } else {
                            model.savingAs = nil
                            model.searchQuery = ""
                        }
                    }
                }
            }
            .searchable(text: $model.searchQuery, prompt: "Address or place")
            .alert("Couldn’t save that place", isPresented: Binding(
                get: { model.saveError != nil }, set: { if !$0 { model.saveError = nil } }
            )) {} message: {
                Text(model.saveError ?? "")
            }
            .onDisappear { model.savingAs = nil }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark) // Part of the always-dark map surface.
    }

    private var savedPlaces: some View {
        Section {
            ForEach(SavedPlaces.Slot.allCases, id: \.self) { slot in
                HStack {
                    Button {
                        if let place = model.saved[slot] { go(to: place) } else { model.savingAs = slot }
                    } label: {
                        row(slot.rawValue, model.saved[slot]?.address ?? "Tap to set", symbol: slot == .home ? "house.fill" : "briefcase.fill")
                    }
                    .accessibilityIdentifier("map.saved.\(slot.rawValue)")
                    if model.saved[slot] != nil {
                        Menu {
                            Button("Change address") { model.savingAs = slot }
                            Button("Remove", role: .destructive) { model.changeSaved { $0.remove(slot) } }
                        } label: {
                            Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel("Change \(slot.rawValue)")
                    }
                }
                .buttonStyle(.borderless)
                .listRowBackground(DriveTheme.surface)
            }
            ForEach(model.saved.others, id: \.self) { place in
                placeRow(place, symbol: "star.fill")
            }
        } header: {
            Text("Saved")
        } footer: {
            Text("Kept on this iPhone and shown in CarPlay.")
        }
    }

    /// The questions appear on the phone, so they are better answered here
    /// than from the driver's seat.
    private var speechRow: some View {
        Button {
            if speechAccess == .denied {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } else {
                Task { speechAccess = await PlaceListener.requestAccess() }
            }
        } label: {
            row("Say addresses in CarPlay",
                speechAccess == .denied ? "Turn on Microphone and Speech Recognition in Settings" : "Allow the microphone and speech recognition",
                symbol: "mic.fill")
        }
        .listRowBackground(DriveTheme.surface)
    }

    private var recentPlaces: [MapDestination] {
        model.recents.filter { !model.saved.contains($0) }
    }

    private func go(to place: MapDestination) {
        model.choose(recent: place)
        dismiss()
    }

    /// A place to drive to, with a star to save or forget it.
    private func placeRow(_ place: MapDestination, symbol: String) -> some View {
        let isSaved = model.saved.contains(place)
        return HStack {
            Button { go(to: place) } label: { row(place.name, place.address, symbol: symbol) }
            Button {
                model.changeSaved { isSaved ? $0.remove(place) : $0.add(place) }
            } label: {
                Image(systemName: isSaved ? "star.slash" : "star").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel(isSaved ? "Remove \(place.name) from saved" : "Save \(place.name)")
        }
        .buttonStyle(.borderless)
        .listRowBackground(DriveTheme.surface)
    }

    private func row(_ title: String, _ subtitle: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(DriveTheme.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            label(title, subtitle)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private var recents: some View {
        Section {
            ForEach(recentPlaces, id: \.self) { place in
                placeRow(place, symbol: "clock")
            }
        } header: {
            HStack {
                Text("Recent")
                Spacer()
                Button("Clear") { model.clearRecents() }
                    .font(.footnote)
                    .accessibilityLabel("Clear recent places")
            }
        } footer: {
            Text("Also shown in CarPlay. Forgotten when Beckify closes.")
        }
    }

    private func label(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.body)
                .foregroundStyle(DriveTheme.text)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(DriveTheme.muted)
            }
        }
    }
}
