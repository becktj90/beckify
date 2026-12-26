import BeckifyMath
import CarPlay
import SwiftUI
import UIKit

/// One-shot main-thread timer aimed at a date. CarPlay screens re-arm it for
/// the exact moment their next update is allowed.
private final class CarPlayRefreshTimer {
    private var timer: Timer?

    func schedule(at date: Date, _ action: @escaping () -> Void) {
        timer?.invalidate()
        let timer = Timer(fire: date, interval: 0, repeats: false) { _ in action() }
        timer.tolerance = 0.02
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
    }
}

/// Everything one CarPlay screen shows, taken at one moment.
private struct CarPlaySnapshot: Equatable {
    let copy: DriveCarPlayCopy
    let tiles: [DriveCarPlayTile]
    let readings: [DriveCarPlayReadingSection]
    let headline: String

    static func current() -> CarPlaySnapshot {
        let units = DriveUnitPreference.region
        let copy = CarPlayCopySource.current().copy
        let inputs = CarPlayCopySource.tileInputs()
        return CarPlaySnapshot(
            copy: copy,
            tiles: DriveCarPlayTiles.makePhoneFirst(inputs, units: units),
            readings: DriveCarPlayReadings.makePhoneFirst(inputs, units: units, link: copy.link),
            headline: DriveCarPlayTiles.headline(flow: DashboardModel.shared.flow, link: copy.link, speedSource: inputs.speedSource)
        )
    }
}

/// Driving-task CarPlay scene. Templates only — no WKWebView, no custom map.
/// Data items refresh at most once every 10 seconds (Apple driving-task rule).
/// Attaches to the shared dashboard model so the trip, regen, efficiency, and
/// weather estimators run while only CarPlay is on screen.
///
/// Root: full-height gauge cards on iOS 26, a grid of retro gauge buttons
/// before that, and a separate Readings tab.
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate, OBDSessionObserving {
    private var interfaceController: CPInterfaceController?
    /// The connected CarPlay scene, kept for its window size: card rows are
    /// packed to the display width (see `cardsPerRow(cardWidth:)`).
    private weak var templateScene: CPTemplateApplicationScene?
    /// Grid home before iOS 26, scrolling full-height cards on iOS 26+. Only one is set.
    private var rootTemplate: CPGridTemplate?
    private var summaryTemplate: CPListTemplate?
    private var readingsTemplate: CPListTemplate?
    private var detailsTemplate: CPListTemplate?
    /// Per-tile detail screen (iOS 26 card row) and which tile it opened on.
    private var gaugeTemplate: CPListTemplate?
    private var gaugeFocus: DriveCarPlayTile.Kind?
    /// The tabs, and the screen a tap opens on top of them.
    private enum Surface { case home, detail }
    private var clock = CarPlayPublishClock<Surface>()
    private var lastHome: CarPlaySnapshot?
    private var lastDetail: CarPlaySnapshot?
    /// GPS speed, weather range and timer-based efficiency change without an
    /// OBD callback, so a timer republishes too. `CarPlayPublishClock` holds
    /// every screen to CarPlay's 10 s driving-task floor.
    private let refreshTimer = CarPlayRefreshTimer()

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        self.interfaceController = interfaceController
        self.templateScene = templateApplicationScene
        OBDBluetoothSession.shared.addObserver(self)
        OBDBluetoothSession.shared.activate()
        DashboardModel.shared.attach(.carPlay)
        // CarPlay can't show the location prompt — it appears on the
        // iPhone — so ask here. Without this, a session that starts in
        // CarPlay never requests authorization and GPS stays dark.
        // No-ops unless authorization is still .notAsked.
        DashboardModel.shared.sensors.requestLocation()
        publish(force: true)
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        refreshTimer.cancel()
        OBDBluetoothSession.shared.removeObserver(self)
        DashboardModel.shared.detach(.carPlay)
        self.interfaceController = nil
        self.templateScene = nil
        rootTemplate = nil
        summaryTemplate = nil
        readingsTemplate = nil
        detailsTemplate = nil
        gaugeTemplate = nil
        gaugeFocus = nil
        clock = CarPlayPublishClock()
        lastHome = nil
        lastDetail = nil
        CarPlayTileRenderer.clearCache()
    }

    func obdSessionDidUpdate() {
        publish(force: false)
    }

    private var gaugeIsOpen: Bool {
        guard let gaugeTemplate else { return false }
        return interfaceController?.templates.contains(gaugeTemplate) ?? false
    }

    private var detailsAreOpen: Bool {
        guard let detailsTemplate else { return false }
        return interfaceController?.templates.contains(detailsTemplate) ?? false
    }

    private func armTimer() {
        let surfaces: [Surface] = gaugeIsOpen || detailsAreOpen ? [.home, .detail] : [.home]
        refreshTimer.schedule(at: clock.nextCheck(for: surfaces, now: Date())) { [weak self] in
            self?.publish(force: false)
            self?.armTimer()
        }
    }

    private func publish(force: Bool) {
        guard let interfaceController else { return }
        let now = Date()
        let homeDue = force || clock.isDue(.home, now: now)
        let detailDue = clock.isDue(.detail, now: now) && (gaugeIsOpen || detailsAreOpen)
        guard homeDue || detailDue else { return }
        let snapshot = CarPlaySnapshot.current()
        let homeChanged = homeDue && (force || snapshot != lastHome)
        let detailChanged = detailDue && snapshot != lastDetail
        guard homeChanged || detailChanged else { return }
        if homeChanged {
            lastHome = snapshot
            clock.mark(.home, at: now)
            updateHome(snapshot, interfaceController: interfaceController)
        }
        if detailChanged {
            lastDetail = snapshot
            clock.mark(.detail, at: now)
            updateDetail(snapshot)
        }
        armTimer()
    }

    private func updateHome(_ snapshot: CarPlaySnapshot, interfaceController: CPInterfaceController) {
        let tiles = snapshot.tiles
        let headline = snapshot.headline
        let sections = readingSections(snapshot.readings, usedItems: 0, usedSections: 0, linkWhenTruncated: false)
        guard rootTemplate != nil || summaryTemplate != nil else {
            let home = makeHome(tiles: tiles, headline: headline, interfaceController: interfaceController)
            let list = CPListTemplate(title: "All readings", sections: sections)
            list.tabTitle = "Readings"
            list.tabImage = UIImage(systemName: "list.bullet")
            readingsTemplate = list
            let tabs = CPTabBarTemplate(templates: [home, list])
            interfaceController.setRootTemplate(tabs, animated: false) { _, _ in }
            return
        }
        if let rootTemplate {
            rootTemplate.updateTitle(headline)
            rootTemplate.updateGridButtons(gridButtons(tiles: tiles, interfaceController: interfaceController))
        }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let summaryTemplate {
            summaryTemplate.updateSections(summarySections(tiles: tiles, headline: headline, interfaceController: interfaceController))
        }
        #endif
        readingsTemplate?.updateSections(sections)
    }

    private func updateDetail(_ snapshot: CarPlaySnapshot) {
        if detailsAreOpen {
            detailsTemplate?.updateSections(readingSections(snapshot.readings, usedItems: 0, usedSections: 0, linkWhenTruncated: false))
        }
        if gaugeIsOpen {
            refreshGauge(tiles: snapshot.tiles, readings: snapshot.readings)
        }
    }

    /// Data for a screen the driver just opened: read now, not left over from
    /// the last publish up to 10 s ago. The screen then waits its own 10 s.
    private func snapshotForOpening() -> CarPlaySnapshot {
        let snapshot = CarPlaySnapshot.current()
        lastDetail = snapshot
        clock.mark(.detail, at: Date())
        return snapshot
    }

    // MARK: Gauges

    /// iOS 26+: full-height cards, the biggest images CarPlay allows.
    /// Earlier iOS: the grid of gauge buttons.
    private func makeHome(
        tiles: [DriveCarPlayTile],
        headline: String,
        interfaceController: CPInterfaceController
    ) -> CPTemplate {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let list = CPListTemplate(
                title: "Beckify Drive",
                sections: summarySections(tiles: tiles, headline: headline, interfaceController: interfaceController)
            )
            list.tabTitle = "Gauges"
            list.tabImage = UIImage(systemName: "gauge.with.dots.needle.67percent")
            summaryTemplate = list
            return list
        }
        #endif
        let grid = CPGridTemplate(title: headline, gridButtons: gridButtons(tiles: tiles, interfaceController: interfaceController))
        grid.tabTitle = "Gauges"
        grid.tabImage = UIImage(systemName: "gauge.with.dots.needle.67percent")
        rootTemplate = grid
        return grid
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private func summarySections(
        tiles: [DriveCarPlayTile],
        headline: String,
        interfaceController: CPInterfaceController
    ) -> [CPListSection] {
        let scale = interfaceController.carTraitCollection.displayScale
        let size = CPListImageRowItemCardElement.maximumFullHeightImageSize
        // iOS 26.0–26.3 can't take an accessibility label, so each card gets a
        // short visible caption and the artwork leaves room for it.
        let needsCaption = !Self.hasElementAccessibilityLabel
        let clusterSpoken = Self.spokenPaceCluster(tiles)
        let cluster = CPListImageRowItemCardElement(
            image: CarPlayTileRenderer.paceClusterImage(
                tiles, headline: headline, size: size, scale: scale, reserveCaption: needsCaption
            ),
            showsImageFullHeight: true,
            title: needsCaption ? "Speed and time savings" : nil,
            subtitle: nil,
            tintColor: nil
        )
        if #available(iOS 26.4, *) {
            cluster.accessibilityLabel = clusterSpoken
        }
        let gaugeCards = tiles.map { tile in
            let card = CPListImageRowItemCardElement(
                image: CarPlayTileRenderer.clusterImage(tile, size: size, scale: scale),
                showsImageFullHeight: true,
                title: needsCaption ? tile.spoken : nil,
                subtitle: nil,
                tintColor: nil
            )
            if #available(iOS 26.4, *) {
                card.accessibilityLabel = Self.spokenCard(tile)
            }
            return card
        }
        // The pace cluster rides in the first gauge row instead of taking a
        // row of its own: alone in its row it filled one ~168 pt card of a
        // ~970 pt content width and pushed every gauge one row lower
        // (head-unit photos, Dec 24). It leads the combined list, so it
        // still opens the screen, and it carries kind .speed, so tapping it
        // opens the speed gauge exactly as its old row handler did.
        let itemBudget = max(1, Int(CPListTemplate.maximumItemCount))
        let elements: [(CPListImageRowItemCardElement, DriveCarPlayTile.Kind)] =
            [(cluster, .speed)] + Array(zip(gaugeCards, tiles.map(\.kind)))
        let rows = gaugeCardRows(
            cards: elements,
            maxRows: itemBudget,
            maxPerRow: cardsPerRow(cardWidth: size.width)
        ) { [weak self] kind in
            self?.showGauge(kind)
        }
        return [CPListSection(items: rows)]
    }

    /// How many cards of this width fit side by side in the CarPlay window.
    /// Card elements are drawn at their image's natural size, leading-aligned
    /// — CarPlay does not stretch them to fill the row — so the count has to
    /// come from the window width. Deciding it from the item budget alone put
    /// two ~168 pt cards in each row of the Bolt's wide display and left the
    /// right ~40% of every row empty (head-unit test, Dec 24). The packing
    /// math itself lives in `CarPlayCardPacking` (BeckifyMath, unit-tested):
    /// it divides the *content* width, not the raw window — the app rail
    /// and list insets take the leading ~14% of the Bolt's window, and the
    /// first width-based pass overshot by a card per row because of it.
    /// Returns 0 when the window size is unknown, which the chunking reads
    /// as "no width cap" and packs from the item budget alone.
    private func cardsPerRow(cardWidth: CGFloat) -> Int {
        let width = templateScene?.carWindow.bounds.width ?? 0
        return CarPlayCardPacking.cardsPerRow(
            windowWidth: Double(width),
            cardWidth: Double(cardWidth),
            systemCap: Int(CPMaximumNumberOfGridImages)
        )
    }

    /// CarPlay keeps only the cards that fit a row, and it drops anything past
    /// `CPMaximumNumberOfGridImages`. Cards are packed across the window's
    /// width (see `cardsPerRow(cardWidth:)`), so a wide display shows every
    /// gauge in a few full rows instead of a narrow two-column strip; the
    /// row budget still caps the total. Rows with more than one card allow
    /// multiple lines, so if a car turns out narrower than the packing
    /// estimated, a row wraps instead of dropping its last card.
    @available(iOS 26.0, *)
    private func gaugeCardRows(
        cards: [(CPListImageRowItemCardElement, DriveCarPlayTile.Kind)],
        maxRows: Int,
        maxPerRow: Int,
        onSelect: @escaping (DriveCarPlayTile.Kind) -> Void
    ) -> [CPListImageRowItem] {
        let chunks = CarPlayCardPacking.chunks(
            count: cards.count,
            maxRows: maxRows,
            maxPerRow: maxPerRow,
            systemCap: Int(CPMaximumNumberOfGridImages)
        )
        var rows: [CPListImageRowItem] = []
        var start = 0
        for chunk in chunks {
            let slice = Array(cards[start..<(start + chunk)])
            let row = CPListImageRowItem(
                text: nil,
                cardElements: slice.map(\.0),
                allowsMultipleLines: chunk > 1
            )
            let kinds = slice.map(\.1)
            row.listImageRowHandler = { _, index, completion in
                if kinds.indices.contains(index) {
                    onSelect(kinds[index])
                }
                completion()
            }
            rows.append(row)
            start += chunk
        }
        return rows
    }

    #endif

    /// "Speed 60 mph. Next +10 3.2 min. Pace 100.0 min. Charge 65 %."
    private static func spokenPaceCluster(_ tiles: [DriveCarPlayTile]) -> String {
        let kinds: [DriveCarPlayTile.Kind] = [.speed, .diminishingReturn, .pace, .charge, .fuel, .range]
        let lines = kinds.compactMap { kind in tiles.first { $0.kind == kind }?.spoken }
        return lines.isEmpty ? spokenSummary(tiles) : lines.joined(separator: ". ")
    }

    /// "Charge 37 %. Power 25 hp est. Speed 40 mph. …"
    private static func spokenSummary(_ tiles: [DriveCarPlayTile]) -> String {
        tiles.map(\.spoken).joined(separator: ". ")
    }

    private func gridButtons(
        tiles: [DriveCarPlayTile],
        interfaceController: CPInterfaceController
    ) -> [CPGridButton] {
        let scale = interfaceController.carTraitCollection.displayScale
        let size = CarPlayTileRenderer.gridImageSize
        return tiles.prefix(Int(CPGridTemplateMaximumItems)).map { tile in
            // Keep the full reading in the template's title as well as the
            // accessibility label, so VoiceOver never depends on image text.
            let button = CPGridButton(
                titleVariants: [tile.spoken],
                image: CarPlayTileRenderer.image(tile, size: size, scale: scale).withRenderingMode(.alwaysOriginal)
            ) { [weak self] _ in
                self?.showGauge(tile.kind)
            }
            button.accessibilityLabel = tile.spoken
            return button
        }
    }

    /// `CPListImageRowItemElement.accessibilityLabel` is iOS 26.4+ in newer SDKs.
    private static var hasElementAccessibilityLabel: Bool {
        if #available(iOS 26.4, *) { return true }
        return false
    }

    /// "Power 54 hp est. Peak 82 hp, torque 200 lb-ft, HV amps 115 A."
    private static func spokenCard(_ tile: DriveCarPlayTile) -> String {
        let extras = tile.readouts
            .filter { $0.value != DriveCarPlayTiles.missing }
            .map { "\($0.label.capitalized) \($0.value)" }
            .joined(separator: ", ")
        return extras.isEmpty ? tile.spoken : "\(tile.spoken). \(extras)."
    }

    // MARK: Gauge detail

    /// iOS 26+ opens the tile as a large retro gauge card, the tapped gauge
    /// first and the rest of the cluster after it. Earlier iOS has no large
    /// image rows, so it opens the text list.
    private func showGauge(_ kind: DriveCarPlayTile.Kind) {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let interfaceController {
            if gaugeIsOpen { return }
            let snapshot = snapshotForOpening()
            guard !snapshot.tiles.isEmpty else {
                showDetails()
                return
            }
            gaugeFocus = kind
            let sections = gaugeSections(tiles: snapshot.tiles, readings: snapshot.readings, focus: kind, interfaceController: interfaceController)
            let template = CPListTemplate(title: "Gauges", sections: sections)
            gaugeTemplate = template
            interfaceController.pushTemplate(template, animated: true) { [weak self] _, _ in self?.armTimer() }
            return
        }
        #endif
        showDetails()
    }

    private func refreshGauge(tiles: [DriveCarPlayTile], readings: [DriveCarPlayReadingSection]) {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let interfaceController, let gaugeTemplate, let gaugeFocus,
           interfaceController.templates.contains(gaugeTemplate) {
            gaugeTemplate.updateSections(gaugeSections(tiles: tiles, readings: readings, focus: gaugeFocus, interfaceController: interfaceController))
        }
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private func gaugeSections(
        tiles: [DriveCarPlayTile],
        readings: [DriveCarPlayReadingSection],
        focus: DriveCarPlayTile.Kind,
        interfaceController: CPInterfaceController
    ) -> [CPListSection] {
        let scale = interfaceController.carTraitCollection.displayScale
        let size = CPListImageRowItemCardElement.maximumFullHeightImageSize
        let ordered = tiles.filter { $0.kind == focus } + tiles.filter { $0.kind != focus }
        let cards = ordered.map { tile in
            // The card image draws its own name, reading and readouts, so no
            // CarPlay caption covers the gauge where VoiceOver can use the
            // accessibility label (26.4+). Before that the caption is the label.
            let card = CPListImageRowItemCardElement(
                image: CarPlayTileRenderer.clusterImage(tile, size: size, scale: scale),
                showsImageFullHeight: true,
                title: Self.hasElementAccessibilityLabel ? nil : tile.spoken,
                subtitle: nil,
                tintColor: nil
            )
            if #available(iOS 26.4, *) {
                card.accessibilityLabel = Self.spokenCard(tile)
            }
            return card
        }
        // Gauges take the list budget first so every card stays reachable.
        // Readings fill whatever rows the car still allows.
        let rows = gaugeCardRows(
            cards: Array(zip(cards, ordered.map(\.kind))),
            maxRows: max(1, Int(CPListTemplate.maximumItemCount)),
            maxPerRow: cardsPerRow(cardWidth: size.width)
        ) { _ in }
        // Every other reading under the cards, so the screen is full of data.
        return [CPListSection(items: rows)]
            + readingSections(readings, usedItems: rows.count, usedSections: 1, linkWhenTruncated: true)
    }
    #endif

    // MARK: Readings

    /// Reading rows that fit after `usedItems` items and `usedSections` sections
    /// (the car sets both limits). Adds an "All readings" link when rows had to
    /// be left off.
    private func readingSections(
        _ readings: [DriveCarPlayReadingSection],
        usedItems: Int,
        usedSections: Int,
        linkWhenTruncated: Bool
    ) -> [CPListSection] {
        var itemBudget = Int(CPListTemplate.maximumItemCount) - usedItems
        var sectionBudget = Int(CPListTemplate.maximumSectionCount) - usedSections
        let total = readings.reduce(0) { $0 + $1.rows.count }
        let truncating = linkWhenTruncated && (total > itemBudget || readings.count > sectionBudget)
        if truncating {
            itemBudget -= 1
            sectionBudget -= 1
        }
        var sections: [CPListSection] = []
        for reading in readings where itemBudget > 0 && sectionBudget > 0 {
            let items: [CPListTemplateItem] = reading.rows.prefix(itemBudget).map(Self.listItem)
            sections.append(CPListSection(items: items, header: reading.header.uppercased(), sectionIndexTitle: nil))
            itemBudget -= items.count
            sectionBudget -= 1
        }
        if truncating {
            let all = CPListItem(text: "All readings", detailText: "Every value, grouped")
            all.accessoryType = .disclosureIndicator
            all.handler = { [weak self] _, completion in
                self?.showDetails()
                completion()
            }
            sections.append(CPListSection(items: [all]))
        }
        return sections
    }

    /// "Charge: 88 %" with the source underneath and a glowing icon.
    private static func listItem(_ row: DriveCarPlayReading) -> CPListItem {
        let missing = row.value == DriveCarPlayTiles.missing
        let color = missing ? UIColor.systemGray : UIColor(DriveTheme.accent)
        let image = UIImage(systemName: row.symbol)?.withTintColor(color, renderingMode: .alwaysOriginal)
        return CPListItem(
            text: "\(row.title): \(row.value)",
            detailText: row.detail.isEmpty ? nil : row.detail,
            image: image
        )
    }

    private func showDetails() {
        guard let interfaceController else { return }
        if detailsAreOpen { return }
        let readings = snapshotForOpening().readings
        let template = CPListTemplate(
            title: "All readings",
            sections: readingSections(readings, usedItems: 0, usedSections: 0, linkWhenTruncated: false)
        )
        detailsTemplate = template
        let push = { [weak self] in
            interfaceController.pushTemplate(template, animated: true) { _, _ in self?.armTimer() }
        }
        // Driving-task apps may stack two templates through iOS 26.3 and
        // three from 26.4, counting the root. From a gauge screen this would
        // be the third, so on older systems it takes the gauge's place.
        if #unavailable(iOS 26.4), gaugeIsOpen {
            interfaceController.popToRootTemplate(animated: false) { _, _ in push() }
        } else {
            push()
        }
    }
}

/// CarPlay Dashboard shortcuts. Same 10-second cadence as the main scene.
final class CarPlayDashboardSceneDelegate: UIResponder, CPTemplateApplicationDashboardSceneDelegate, OBDSessionObserving {
    private var dashboardController: CPDashboardController?
    private enum Surface { case shortcuts }
    private var clock = CarPlayPublishClock<Surface>()
    private var lastCopy: DriveCarPlayCopy?
    /// The button titles as last published. The change check compares
    /// these — the phone-derived values actually on the buttons — and not
    /// only the OBD-derived copy (Codex P2 on #552): on a GPS-only drive
    /// the copy never changes, so comparing it alone left the shortcuts
    /// frozen at their first values.
    private var lastShown: [String]?
    /// GPS speed and the phone estimators change without an OBD callback,
    /// so a timer republishes too (still held to 10 s by
    /// `CarPlayPublishClock`), mirroring the main scene's.
    private let refreshTimer = CarPlayRefreshTimer()

    func templateApplicationDashboardScene(
        _ templateApplicationDashboardScene: CPTemplateApplicationDashboardScene,
        didConnect dashboardController: CPDashboardController,
        to window: UIWindow
    ) {
        self.dashboardController = dashboardController
        OBDBluetoothSession.shared.addObserver(self)
        OBDBluetoothSession.shared.activate()
        DashboardModel.shared.attach(.carPlayDashboard)
        // Same CarPlay-first location ask as the main scene: the prompt
        // surfaces on the iPhone. No-ops unless still .notAsked.
        DashboardModel.shared.sensors.requestLocation()
        publish(force: true)
    }

    func templateApplicationDashboardScene(
        _ templateApplicationDashboardScene: CPTemplateApplicationDashboardScene,
        didDisconnect dashboardController: CPDashboardController,
        from window: UIWindow
    ) {
        refreshTimer.cancel()
        OBDBluetoothSession.shared.removeObserver(self)
        DashboardModel.shared.detach(.carPlayDashboard)
        self.dashboardController = nil
        clock = CarPlayPublishClock()
        lastCopy = nil
        lastShown = nil
    }

    func obdSessionDidUpdate() {
        publish(force: false)
    }

    private func armTimer() {
        refreshTimer.schedule(at: clock.nextCheck(for: [.shortcuts], now: Date())) { [weak self] in
            self?.publish(force: false)
            self?.armTimer()
        }
    }

    private func publish(force: Bool) {
        guard let dashboardController else { return }
        let now = Date()
        guard force || clock.isDue(.shortcuts, now: now) else { return }
        let copy = CarPlayCopySource.current().copy
        // Rebuild (Dec 20, 2026): the dashboard shortcuts are the phone-first
        // pair — GPS speed and the diminishing-return gauge — so they work
        // in any car, with or without an OBD adapter.
        let inputs = CarPlayCopySource.tileInputs()
        let tiles = DriveCarPlayTiles.makePhoneFirst(inputs, units: DriveUnitPreference.region)
        // No speed tile means no fix yet (the phone-first builder drops
        // missing values), so say that instead of falling back to the
        // OBD copy or a bare label that never changes.
        let speedTitle = tiles.first { $0.kind == .speed }?.spoken ?? "Waiting for GPS fix"
        let returnTitle = tiles.first { $0.kind == .diminishingReturn }?.spoken ?? "Waiting for GPS fix"
        let shown = [speedTitle, returnTitle]
        guard force || copy != lastCopy || shown != lastShown else { return }
        lastCopy = copy
        lastShown = shown
        clock.mark(.shortcuts, at: now)
        let speedButton = CPDashboardButton(
            titleVariants: [speedTitle],
            subtitleVariants: ["Speed"],
            image: Self.symbol("speedometer")
        )
        let returnButton = CPDashboardButton(
            titleVariants: [returnTitle],
            subtitleVariants: ["Diminishing return"],
            image: Self.symbol("hourglass")
        )
        dashboardController.shortcutButtons = [speedButton, returnButton]
        armTimer()
    }

    private static func symbol(_ name: String) -> UIImage {
        let config = UIImage.SymbolConfiguration(pointSize: 24, weight: .semibold)
        return UIImage(systemName: name, withConfiguration: config) ?? UIImage()
    }
}

/// CarPlay text in the iPhone's region units (Settings → General → Language
/// & Region), read on every publish so a region change shows up within 10 s.
/// The phone dashboard's own unit toggles do not apply here.
enum CarPlayCopySource {
    static func current() -> (copy: DriveCarPlayCopy, extras: DriveCarPlayExtras) {
        let units = DriveUnitPreference.region
        let session = OBDBluetoothSession.shared
        let copy = DrivePresentationBuilder.make(
            profile: session.profile,
            book: session.book,
            now: Date(),
            planning: session.planning,
            trip: session.trip,
            link: session.carPlayLink,
            units: units
        ).carPlay
        return (copy, DashboardModel.shared.carPlayExtras(units: units))
    }

    /// Numbers behind the CarPlay gauge tiles, from the shared dashboard model.
    static func tileInputs() -> DriveCarPlayTileInputs {
        tileInputs(from: DashboardModel.shared)
    }

    /// Same inputs from a specific model — the phone dashboard builds its
    /// phone-first tiles from its own model rather than the shared one
    /// (they differ in previews and fixtures).
    static func tileInputs(from model: DashboardModel) -> DriveCarPlayTileInputs {
        let speed = model.liveSpeed
        let energy = model.insights.energy
        return DriveCarPlayTileInputs(
            layout: model.layout,
            socPercent: model.value(.displayedSocPercent).value,
            powerKW: model.powerKW,
            peakPowerKW: model.insights.peakPowerKW,
            flow: model.flow,
            speedKph: speed?.kph,
            speedSource: speed?.source.rawValue,
            rangeMiles: model.planningRangeMiles,
            weatherRangeMiles: model.weatherAdjustment?.adjustedMiles,
            // Same figure range uses: typed, else measured this trip, else the profile default.
            whPerMile: model.effectivePlanning.inputs.whPerMile,
            packTempC: model.value(.packTempC).value,
            rpm: model.value(.rpm).value,
            coolantC: model.value(.coolantC).value,
            fuelPercent: model.value(.fuelLevelPercent).value,
            moduleVolts: model.value(.moduleVolts).value,
            ambientC: model.value(.ambientC).value,
            hvCurrentAmps: model.value(.hvCurrentAmps).value,
            torqueNm: model.torqueNm,
            tripKm: model.trip.startedAt == nil
                ? (model.insights.gpsTrip.distanceKilometers > 0 ? model.insights.gpsTrip.distanceKilometers : nil)
                : model.trip.distanceKilometers,
            maxSpeedKph: model.trip.maxSpeedKph ?? model.insights.gpsTrip.maxSpeedKph,
            avgSpeedKph: model.trip.averageMovingSpeedKph ?? model.insights.gpsTrip.averageMovingSpeedKph,
            regenKWh: energy.isEmpty ? nil : energy.regenKWh,
            netKWh: energy.isEmpty ? nil : energy.netKWh,
            regenScore: model.insights.regen.score,
            motorTempC: model.value(.motorTempC).value,
            planningUsesDefaults: model.planningRangeMiles != nil && model.effectivePlanning.usesDefaults,
            // Efficiency provenance on its own (Codex P2 on #552): the
            // best-range-speed tile calibrates from the Wh/mi whenever the
            // Wh/mi itself is typed or measured, even when the pack size
            // still comes from the profile defaults.
            efficiencyUsesDefaults: model.effectivePlanning.whPerMileUsesDefaults,
            rangeLowMiles: model.rangeBandMiles?.low,
            rangeHighMiles: model.rangeBandMiles?.high,
            driveSkillScore: model.insights.skill.score,
            driveSkillTier: model.insights.skill.tier?.title,
            harshBrakes: model.insights.skill.harshBrakes,
            harshAccels: model.insights.skill.harshAccels,
            hardCorners: model.insights.skill.hardCorners,
            weatherRangeHint: model.weatherRangeHint,
            weatherRangeTempOnly: model.weatherAdjustmentIsTempOnly,
            gpsSpeedKph: model.hasLiveFix ? model.gpsSpeed?.value : nil,
            gradePercent: model.hasLiveFix ? model.insights.grade.gradePercent : nil,
            altitudeMeters: model.hasLiveFix ? model.sensors.altitudeMeters : nil,
            // Course over ground while moving beats the compass heading.
            headingDegrees: (model.hasLiveFix ? model.sensors.courseDegrees : nil) ?? model.sensors.headingDegrees,
            gForce: model.sensors.gForce.aligned ? model.sensors.gForce.tracker.current?.magnitude : nil,
            peakG: model.sensors.gForce.tracker.peak > 0 ? model.sensors.gForce.tracker.peak : nil,
            pressureKPa: model.sensors.pressureKPa,
            phoneBattery: model.sensors.batteryLevel,
            weatherTempC: model.usableWeather?.temperatureC,
            windSpeedMps: model.usableWeather?.windSpeedMps,
            headwindMps: model.usableWeather.flatMap {
                RangeWeatherModel.headwindMps(
                    windSpeedMps: $0.windSpeedMps,
                    windFromDegrees: $0.windFromDegrees,
                    courseDegrees: model.sensors.courseDegrees
                )
            },
            engineLoadPercent: model.value(.engineLoadPercent).value,
            throttlePercent: model.value(.throttlePercent).value,
            remainingLifePercent: model.layout == .ev
                ? model.value(.hybridRemainingLifeHDPercent).value
                : model.value(.hybridRemainingLifePercent).value,
            capacityAh: model.value(.capacityAh).value,
            // The shared 0–60 timer, snapshotted with the model's clock —
            // the same pairing the phone card renders.
            zeroToSixty: model.insights.zeroToSixty,
            zeroToSixtyNow: model.now,
            cabinAir: model.cabinAir.glance(now: model.now)
        )
    }
}
