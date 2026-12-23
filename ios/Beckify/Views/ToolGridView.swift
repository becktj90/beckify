import SwiftUI
import StoreKit
import BeckifyMath

/// Premium adaptive tool launcher — Field vs Toolkit, search, favorites,
/// recents, and shelf hierarchy with original schematic icons in soft wells.
///
/// Home shows short shelf cards (not every tile). Opening a shelf pushes a
/// dedicated grid screen. That keeps scroll identity stable when favoriting,
/// returning from a tool, toggling Field/Toolkit, or dismissing search — the
/// long LazyVGrid no longer lives on the root scroll view.
struct ToolGridView: View {
    @EnvironmentObject private var favorites: FavoritesStore
    @ObservedObject private var reviewAsk = ReviewAskStore.shared
    @ObservedObject private var recents = RecentToolsStore.shared
    @Binding var homeArea: ToolHomeArea
    @State private var query = ""
    @ObservedObject private var shortcuts = ShortcutRouter.shared
    @StateObject private var kits = ToolKits()
    @EnvironmentObject private var jobs: JobStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showingRecent = false
    @Binding var path: NavigationPath
    @State private var appeared = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview

    init(homeArea: Binding<ToolHomeArea>, path: Binding<NavigationPath>) {
        _homeArea = homeArea
        _path = path
    }

    /// Wide enough that two-line titles like "Conductor Cost Optimizer"
    /// fit on iPhone without a mid-word ellipsis. Compact phones land on
    /// two columns; iPad still uses an adaptive grid.
    private var columns: [GridItem] {
        typeSize.isAccessibilitySize ? [GridItem(.flexible())] : ToolShelfGridLayout.columns(sizeClass: sizeClass)
    }


    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Editable Pinned strip — same store as Favorites tab (ordered).
    private var pinnedTools: [ToolDefinition] {
        favorites.orderedIDs.compactMap { id in
            ToolboxCatalog.tools.first { $0.id == id }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.md) {
                    if !isSearching {
                        quickAccess
                        KitsHome(kits: kits, area: homeArea) { path.append($0) }
                        homeShelfCards
                    } else {
                        searchResultSections
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
                .padding(.top, 4)
                // Favorites / Recents membership changes must not animate the
                // root layout — that was the main "menu hop" when starring or
                // returning from a tool that updates Recents.
                .animation(nil, value: favorites.orderedIDs)
                .animation(nil, value: recents.recentIDs)
                .animation(nil, value: homeArea)
                .animation(nil, value: isSearching)
            }
            .scrollDismissesKeyboard(.immediately)
            .background {
                ZStack {
                    Theme.ambientBackground.ignoresSafeArea()
                    AmbientGlowOrbs()
                }
            }
            .navigationTitle("Beckify")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search tools, kits and jobs")
            .autocorrectionDisabled()
            .safeAreaInset(edge: .top, spacing: 0) {
                if !isSearching {
                    stickyAreaPicker
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SettingsToolbarButton()
                }
            }
            .navigationDestination(for: KitRoute.self) { KitDetail(kits: kits, route: $0) }
            .navigationDestination(for: UUID.self) { id in
                if let job = jobs.jobs.first(where: { $0.id == id }) { JobDetailView(job: job) }
            }
            // Register shelves and tools separately on the stable root, outside
            // the lazy grids. Each push remains its own native back-stack entry.
            .navigationDestination(for: ToolShelfKind.self) { shelf in
                ToolShelfScreen(shelf: shelf, columns: columns)
            }
            .navigationDestination(for: ToolID.self) { id in
                CalculatorHostView(toolID: id)
                    .onAppear { recents.record(id) }
            }
            .onChange(of: path) { oldPath, newPath in
                // End of a tool / shelf sequence — user is back on home.
                // Never ask from a Save tap or from first-launch onAppear.
                if !oldPath.isEmpty && newPath.isEmpty {
                    reviewAsk.presentIfEligible(
                        { requestReview() },
                        currentVersion: ReviewAskStore.marketingVersion
                    )
                }
            }
            .onChange(of: shortcuts.pending, initial: true) { _, _ in
                guard let request = shortcuts.take() else { return }
                path = NavigationPath()
                switch request {
                case .job(let text): query = text
                case .tool(let id):
                    query = ""
                    path.append(id)
                }
            }
            .onChange(of: homeArea) { _, _ in
                // Area switch replaces shelf cards only; keep scroll calm.
                query = ""
            }
            .onAppear {
                guard !appeared else { return }
                BeckifyMotion.withOptionalAnimation(
                    BeckifyMotion.homeReveal,
                    reduceMotion: reduceMotion
                ) {
                    appeared = true
                }
            }
        }
        .environment(\.openRelatedTool, { id in
            path.append(id)
            recents.record(id)
        })
    }

    // MARK: - Sticky chrome

    private var stickyAreaPicker: some View {
        Picker("Home area", selection: $homeArea) {
            Text(L(ToolHomeArea.field.title)).tag(ToolHomeArea.field)
            Text(L(ToolHomeArea.toolkit.title)).tag(ToolHomeArea.toolkit)
        }
        .segmentedControlStyle()
        .padding(.horizontal, 18)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .accessibilityIdentifier("homeAreaPicker")
    }

    @ViewBuilder private var quickAccess: some View {
        if !pinnedTools.isEmpty || !recents.tools.isEmpty {
            let recent = pinnedTools.isEmpty || (showingRecent && !recents.tools.isEmpty)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 16) {
                    if !pinnedTools.isEmpty {
                        quickTab("Pinned", selected: !recent) { showingRecent = false }
                    }
                    if !recents.tools.isEmpty {
                        quickTab("Recent", selected: recent) { showingRecent = true }
                    }
                    Spacer()
                    NavigationLink(value: ToolID.spanishTranslator) {
                        Label("Crew Talk", systemImage: "waveform")
                            .font(.subheadline.weight(.semibold))
                    }.accessibilityIdentifier("homeFeaturedCrewTalk")
                }
                avatarStrip(tools: recent ? recents.tools : pinnedTools,
                            accessibilityNamePrefix: recent ? "Recent" : "Pinned", pinContextMenu: true)
                    .id(recent)
            }
        }
    }

    private func quickTab(_ title: LocalizedStringKey, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).foregroundStyle(selected ? Theme.foreground : Theme.muted)
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) {
                    Capsule().fill(selected ? Theme.accent : .clear).frame(height: 3)
                }
        }.accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var searchResultSections: some View {
        let search = WorkspaceSearch(query)
        let tools = ToolboxCatalog.matching(query)
        let notes = jobs.jobs.filter { $0.matches(search) }
        let groups = kits.saved.filter { search.score(title: $0.name, details: "") != nil }
        let entry = QuickEntry.parse(query).flatMap(QuickStart.init)
        if tools.isEmpty && notes.isEmpty && groups.isEmpty && entry == nil {
            ContentUnavailableView.search(text: query)
        } else {
            LazyVStack(alignment: .leading, spacing: 10) {
                if let entry {
                    QuickStartCard(start: entry) {
                        entry.apply()
                        path.append(entry.tool)
                    }
                }
                if !groups.isEmpty {
                    Text("Tool kits").font(.headline)
                    ForEach(groups) { kit in
                        NavigationLink(value: KitRoute(id: kit.id)) {
                            Label(kit.name, systemImage: "checklist").frame(minHeight: 44)
                        }
                    }
                }
                if !notes.isEmpty {
                    Text("Jobs").font(.headline)
                    ForEach(notes) { job in
                        NavigationLink(value: job.id) {
                            Label(job.name, systemImage: "note.text").frame(minHeight: 44)
                        }
                    }
                }
                if !tools.isEmpty {
                    Text("Tools").font(.headline)
                    ForEach(tools) { tool in
                        HStack(spacing: 10) {
                            NavigationLink(value: tool.id) {
                                HStack(spacing: 12) {
                                    IconWell(toolID: tool.id, size: 44)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(L(tool.title)).font(.headline)
                                        Text(L(ToolboxCatalog.shelf(of: tool.id).title))
                                            .font(.caption.weight(.medium)).foregroundStyle(Theme.accent)
                                        Text(L(tool.subtitle)).font(.caption).foregroundStyle(Theme.muted)
                                    }
                                    Spacer(minLength: 0)
                                }.contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("search." + tool.id.rawValue)
                            FavoriteToggleButton(isOn: favorites.isFavorite(tool.id), name: L(tool.title)) {
                                favorites.toggle(tool.id)
                            }
                        }
                        .padding(12).glassCard()
                    }
                }
            }
        }
    }

    /// One card per shelf in the selected home area — opens a dedicated grid.
    @ViewBuilder
    private var homeShelfCards: some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            HStack(spacing: 8) {
                Capsule(style: .continuous)
                    .fill(Theme.accent.opacity(0.85))
                    .frame(width: 3, height: 12)
                Text("Browse").font(.headline)
                Spacer()
                Text("\(ToolboxCatalog.tools(in: homeArea).count) tools").font(.caption).foregroundStyle(Theme.muted)
            }
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                ForEach(ToolShelfKind.shelves(in: homeArea), id: \.self) { shelf in
                    let tools = ToolboxCatalog.tools(on: shelf)
                    if !tools.isEmpty {
                        NavigationLink(value: shelf) {
                            ShelfCard(shelf: shelf, previewTools: Array(tools.prefix(4)))
                        }
                        .buttonStyle(ToolTileButtonStyle())
                        .accessibilityIdentifier("shelfCard.\(shelf.rawValue)")
                    }
                }
            }
        }
        .opacity(appeared || reduceMotion ? 1 : 0)
        .offset(y: appeared || reduceMotion ? 0 : 12)
    }

    @ViewBuilder
    private func avatarStrip(
        tools: [ToolDefinition],
        accessibilityNamePrefix: String? = nil,
        pinContextMenu: Bool = false
    ) -> some View {
        let strip = VStack(alignment: .leading, spacing: Theme.Space.xxs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.sm) {
                    ForEach(tools) { tool in
                        avatarStripLink(
                            tool: tool,
                            accessibilityNamePrefix: accessibilityNamePrefix,
                            pinContextMenu: pinContextMenu
                        )
                    }
                }
                .padding(.vertical, 2)
            }
        }
        if accessibilityNamePrefix != nil {
            strip
                .accessibilityElement(children: .contain)
                .accessibilityLabel(accessibilityNamePrefix == "Pinned" ? "Pinned tools" : "\(accessibilityNamePrefix ?? "") access")
        } else {
            strip
        }
    }

    @ViewBuilder
    private func avatarStripLink(
        tool: ToolDefinition,
        accessibilityNamePrefix: String?,
        pinContextMenu: Bool = false
    ) -> some View {
        let link = NavigationLink(value: tool.id) {
            VStack(spacing: 5) {
                IconWell(toolID: tool.id, size: 48, circular: true)
                    .tileLift(
                        tint: Theme.categoryColors(
                            ToolboxCatalog.category(of: tool.id) ?? .power
                        ).primary,
                        radius: 10,
                        opacity: 0.2
                    )
                Text(L(tool.title))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Theme.foreground)
                    .multilineTextAlignment(.center)
                    // Wrap instead of clipping: "Instrumentation Amplifier" needs three lines at this width.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 84)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            accessibilityNamePrefix.map { "\($0), \(L(tool.title))" } ?? L(tool.title)
        )
        .accessibilityHint(L(tool.subtitle))
        .contextMenu {
            if pinContextMenu {
                Button {
                    favorites.toggle(tool.id)
                } label: {
                    Label(
                        favorites.isFavorite(tool.id) ? "Unpin" : "Pin",
                        systemImage: favorites.isFavorite(tool.id) ? "star.slash" : "star"
                    )
                }
            }
        }
        if accessibilityNamePrefix == "Pinned" {
            link.accessibilityIdentifier("pinnedTool.\(tool.id.rawValue)")
        } else if accessibilityNamePrefix != nil {
            link.accessibilityIdentifier("quickTool.\(tool.id.rawValue)")
        } else {
            link
        }
    }
}

// MARK: - Shelf screen

/// Dedicated grid for one shelf. Keeps home scroll short and identity-stable.
struct ToolShelfScreen: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter = ""
    let shelf: ToolShelfKind
    let columns: [GridItem]

    private var tools: [ToolDefinition] {
        let all = ToolboxCatalog.tools(on: shelf)
        guard !filter.isEmpty else { return all }
        let hits = Set(ToolboxCatalog.matching(filter).map(\.id))
        return all.filter { hits.contains($0.id) }
    }

    var body: some View {
        ScrollView {
            ToolCategoryGrid(
                title: L(shelf.title),
                tools: tools,
                columns: typeSize.isAccessibilitySize ? [GridItem(.flexible())] : columns,
                showAreaBadge: false,
                showsSectionChrome: false
            )
            .padding(.horizontal, 18)
            .padding(.bottom, 28)
            .padding(.top, 10)
        }
        .background {
            ZStack {
                Theme.ambientBackground.ignoresSafeArea()
                AmbientGlowOrbs()
            }
        }
        .searchable(text: $filter, prompt: "Search this shelf")
        .overlay { if tools.isEmpty { ContentUnavailableView.search(text: filter) } }
        .navigationTitle(L(shelf.title))
        .supportLegacyBackSwipe()
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Shared grid

enum ToolShelfGridLayout {
    static func columns(sizeClass: UserInterfaceSizeClass?) -> [GridItem] {
        // Denser tiles so more icons show on home shelf screens.
        let minimum: CGFloat = sizeClass == .regular ? 128 : 118
        return [GridItem(.adaptive(minimum: minimum), spacing: 10)]
    }

    /// Smallest tile height. Tiles grow past this so a wrapped title and the whole subtitle always
    /// show, and a row stretches every tile to its tallest neighbor so edges stay even.
    static let tileHeight: CGFloat = 160
}

/// Section chrome + LazyVGrid of tool tiles. Used by search results and shelf screens.
struct ToolCategoryGrid: View {
    let title: String
    let tools: [ToolDefinition]
    let columns: [GridItem]
    var showAreaBadge: Bool = false
    var showsSectionChrome: Bool = true
    @EnvironmentObject private var favorites: FavoritesStore

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            if showsSectionChrome {
                HStack(spacing: 8) {
                    Capsule(style: .continuous)
                        .fill(Theme.accent.opacity(0.85))
                        .frame(width: 3, height: 12)
                    Text(L(title).uppercased())
                        .font(Theme.TypeRole.sectionLabel)
                        .tracking(1.0)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.top, 4)
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(tools) { tool in
                    NavigationLink(value: tool.id) {
                        ToolTile(
                            tool: tool,
                            isFavorite: favorites.isFavorite(tool.id),
                            showArea: showAreaBadge
                        )
                    }
                    .buttonStyle(ToolTileButtonStyle())
                    .contextMenu {
                        Button {
                            favorites.toggle(tool.id)
                        } label: {
                            Label(
                                favorites.isFavorite(tool.id) ? "Unpin from home" : "Pin to home",
                                systemImage: favorites.isFavorite(tool.id) ? "star.slash" : "star"
                            )
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Shelf card

/// Compact home entry for one shelf — preview wells, no tool-count capsule.
private struct ShelfCard: View {
    let shelf: ToolShelfKind
    let previewTools: [ToolDefinition]

    private var borderTint: Color {
        Theme.categoryColors(shelf.category).primary
    }

    var body: some View {
        HStack(spacing: 16) {
            if let first = previewTools.first {
                IconWell(toolID: first.id, size: 44)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(L(shelf.title))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L(shelfHomeHint))
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .glassCard(corner: Theme.Radius.tile, tint: borderTint)
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(shelf.title)
        .accessibilityHint(shelfHomeHint)
        .accessibilityAddTraits(.isButton)
    }

    private var shelfHomeHint: String {
        switch shelf {
        case .jobsite: return "Voltage drop, ampacity, conduit fill, receptacles…"
        case .wiring: return "Tray, flexible cable, conductor cost and length…"
        case .motors: return "FLA tables, nameplate, speed and torque."
        case .power: return "kVA, transformers, solar, UPS…"
        case .controls: return "Loops, panels, phasors, Modbus…"
        case .magnetics: return "Cores, solenoids, flux, and EM fields."
        case .instruments: return "RF, mic, motion, RigScope…"
        case .crew: return "Crew Talk, schedules, tables…"
        case .codeSafety: return "NFPA 780 lightning, hazardous locations…"
        case .basics: return "Ohm's Law, divider, RC, units…"
        case .electronics: return "Lab, op-amp workbench, noise, regulators…"
        case .rfOptics: return "RF link, fiber, laser beams."
        case .build: return "Heaters, e-bike, battery packs."
        case .math: return "Statistics and number bases."
        }
    }
}

// MARK: - Tile

/// One grid tile: soft icon well on glass, title, and compact subtitle.
struct ToolTile: View {
    let tool: ToolDefinition
    var isFavorite: Bool
    var showArea: Bool = false

    private var category: ToolCategory? { ToolboxCatalog.category(of: tool.id) }
    private var area: ToolHomeArea { ToolboxCatalog.area(of: tool.id) }
    private var borderTint: Color {
        category.map { Theme.categoryColors($0).primary } ?? Theme.accent
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                IconWell(toolID: tool.id, size: 56)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)

                if isFavorite {
                    Image(systemName: "star.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.energized)
                        .padding(8)
                        .accessibilityHidden(true)
                }
            }

            VStack(spacing: 3) {
                // No line limit and a vertical fixedSize: the text takes the lines it needs, so a long
                // name like "Heater Design Wizard" wraps instead of ending in an ellipsis.
                Text(L(tool.title))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.foreground)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if showArea {
                    HomeAreaBadge(area: area)
                }
                Text(L(tool.subtitle))
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 4)
            .padding(.bottom, 4)

            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .frame(minHeight: ToolShelfGridLayout.tileHeight, maxHeight: .infinity, alignment: .top)
        .glassCard(corner: Theme.Radius.tile, tint: borderTint)
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(showArea ? "\(tool.title), \(area.title)" : tool.title)
        .accessibilityHint(L(tool.subtitle))
        .accessibilityIdentifier("toolTile.\(tool.id.rawValue)")
    }
}

/// Press feedback without spring noise. Honors Reduce Motion.
private struct ToolTileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : BeckifyMotion.tilePress, value: configuration.isPressed)
    }
}

/// Soft atmospheric orbs behind the grid — teal/copper brand, not purple glow.
private struct AmbientGlowOrbs: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.accent.opacity(0.10))
                .frame(width: 280, height: 280)
                .blur(radius: 60)
                .offset(x: -120, y: -180)
            Circle()
                .fill(Theme.energized.opacity(0.07))
                .frame(width: 220, height: 220)
                .blur(radius: 50)
                .offset(x: 140, y: 320)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Concentric rings for the hero panel — instrument / radar language.
private struct ConcentricRings: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width * 0.78, y: size.height * 0.42)
            for i in 1...4 {
                let radius = CGFloat(i) * min(size.width, size.height) * 0.14
                let rect = CGRect(
                    x: center.x - radius,
                    y: center.y - radius,
                    width: radius * 2,
                    height: radius * 2
                )
                context.stroke(
                    Path(ellipseIn: rect),
                    with: .color(Color.white.opacity(0.10 - Double(i) * 0.015)),
                    lineWidth: 1
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#Preview("Home — light") {
    RootView()
        .environmentObject(JobStore())
        .environmentObject(FavoritesStore())
}

#Preview("Home — dark") {
    RootView()
        .environmentObject(JobStore())
        .environmentObject(FavoritesStore())
        .preferredColorScheme(.dark)
}

#Preview("Home — large type") {
    RootView()
        .environmentObject(JobStore())
        .environmentObject(FavoritesStore())
        .environment(\.sizeCategory, .accessibilityExtraExtraLarge)
}
