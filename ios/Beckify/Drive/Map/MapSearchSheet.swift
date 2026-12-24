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
                if model.completions.isEmpty {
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
                            VStack(alignment: .leading, spacing: 2) {
                                Text(completion.title)
                                    .font(.body)
                                    .foregroundStyle(DriveTheme.text)
                                if !completion.subtitle.isEmpty {
                                    Text(completion.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(DriveTheme.muted)
                                }
                            }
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
}
