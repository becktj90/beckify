import SwiftUI
import BeckifyMath

/// Pinned tools for one-tap access — like the starred-tools list in EE-toolkit-style apps.
struct FavoritesView: View {
    @EnvironmentObject private var favorites: FavoritesStore
    @Environment(\.browseFieldHome) private var browseFieldHome

    @State private var path: [ToolID] = []
    @State private var adding = false

    private var tools: [ToolDefinition] {
        favorites.orderedIDs.compactMap { id in
            ToolboxCatalog.tools.first { $0.id == id }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if tools.isEmpty {
                    ContentUnavailableView {
                        Label("No pinned tools yet", systemImage: "star")
                    } description: {
                        Text("Pin tools from a shelf or search — including Crew Talk — for one-tap access here and on home.")
                    } actions: {
                        Button("Add tools") { adding = true }
                            .buttonStyle(.borderedProminent)
                        Button("Browse Field") {
                            browseFieldHome()
                        }
                        .accessibilityIdentifier("browseFieldButton")
                    }
                } else {
                    List {
                        ForEach(tools) { tool in
                            NavigationLink(value: tool.id) {
                                FavoriteRowLabel(tool: tool)
                            }
                            .listRowBackground(FavoriteRowBackground(toolID: tool.id))
                            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                            .listRowSeparator(.hidden)
                        }
                        .onDelete { offsets in
                            for index in offsets { favorites.toggle(tools[index].id) }
                        }
                        .onMove { favorites.move(from: $0, to: $1) }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Favorites")
            // Related-tool buttons inside a calculator push onto this stack.
            .navigationDestination(for: ToolID.self) { id in
                CalculatorHostView(toolID: id).onAppear { RecentToolsStore.shared.record(id) }
            }
            .sheet(isPresented: $adding) { FavoritePicker() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SettingsToolbarButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { adding = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add favorite tools")
                        .accessibilityIdentifier("addFavorite")
                }
                if !tools.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        EditButton()
                    }
                }
            }
            .background {
                ZStack {
                    Theme.ambientBackground.ignoresSafeArea()
                    Circle()
                        .fill(Theme.accent.opacity(0.08))
                        .frame(width: 240, height: 240)
                        .blur(radius: 50)
                        .offset(x: -100, y: -160)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .environment(\.openRelatedTool) { path.append($0) }
    }
}

private struct FavoritePicker: View {
    @EnvironmentObject private var favorites: FavoritesStore
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List(ToolboxCatalog.matching(search)) { tool in
                HStack(spacing: 12) {
                    IconWell(toolID: tool.id, size: 36).accessibilityHidden(true)
                    Text(L(tool.title))
                    Spacer()
                    FavoriteToggleButton(isOn: favorites.isFavorite(tool.id), name: L(tool.title)) {
                        favorites.toggle(tool.id)
                    }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search tools")
            .navigationTitle("Add favorites")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

private struct FavoriteRowLabel: View {
    let tool: ToolDefinition

    private var area: ToolHomeArea { ToolboxCatalog.area(of: tool.id) }

    var body: some View {
        HStack(spacing: 14) {
            IconWell(toolID: tool.id, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(L(tool.title))
                        .font(.headline)
                        .foregroundStyle(Theme.foreground)
                    HomeAreaBadge(area: area)
                }
                Text(L(tool.subtitle))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(tool.title), \(area.title)")
        .accessibilityHint(tool.subtitle)
        .accessibilityIdentifier("toolRow.\(tool.id.rawValue)")
    }
}

private struct FavoriteRowBackground: View {
    let toolID: ToolID

    private var tint: Color {
        let category = ToolboxCatalog.category(of: toolID)
        return category.map { Theme.categoryColors($0).primary } ?? Theme.accent
    }

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
            .fill(Theme.glassFill)
            .background {
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .fill(.ultraThinMaterial)
            }
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .stroke(Theme.glassStroke, lineWidth: Theme.Stroke.hairline)
            )
            .tileLift(tint: tint, radius: 10, opacity: 0.10)
            .padding(.vertical, 3)
    }
}
