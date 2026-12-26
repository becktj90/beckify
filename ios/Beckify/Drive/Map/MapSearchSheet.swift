import BeckifyMath
import MapKit
import SwiftUI

/// Destination search: a query field over MKLocalSearchCompleter results.
/// Tapping a result resolves it to a place and starts routing; the sheet
/// dismisses itself through the model.
struct MapSearchSheet: View {
    @ObservedObject var model: DriveMapModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if model.searchQuery.isEmpty, !model.recents.isEmpty {
                    recents
                } else if model.completions.isEmpty {
                    ContentUnavailableView(
                        model.searchQuery.isEmpty ? "Search for a place" : "No matches",
                        systemImage: "magnifyingglass",
                        description: Text(model.searchQuery.isEmpty
                            ? "Street addresses, businesses, and landmarks. Routes start from your current location."
                            : "Nothing nearby matches that search.")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(model.completions, id: \.self) { completion in
                        Button {
                            model.choose(completion: completion)
                            dismiss()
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
            .navigationTitle("Where to?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .searchable(text: $model.searchQuery, prompt: "Address or place")
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark) // Part of the always-dark map surface.
    }

    private var recents: some View {
        Section {
            ForEach(model.recents, id: \.self) { place in
                Button {
                    model.choose(recent: place)
                    dismiss()
                } label: {
                    label(place.name, place.address)
                }
                .listRowBackground(DriveTheme.surface)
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
