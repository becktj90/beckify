import BeckifyMath
import CarPlay
import Combine
import MapKit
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
    let tiles: [DriveCarPlayTile]
    let readings: [DriveCarPlayReadingSection]
    let headline: String
    /// The Car tab's. Two cars can share every reading, so a change of car has
    /// to count as a change by itself.
    let car: VehicleSelection?
    let assumedCar: String?

    static func current() -> CarPlaySnapshot {
        let units = DriveUnitPreference.region
        let link = OBDBluetoothSession.shared.carPlayLink
        let inputs = CarPlayCopySource.tileInputs()
        let tiles = DriveCarPlayTiles.makePhoneFirst(inputs, units: units)
        return CarPlaySnapshot(
            tiles: tiles,
            readings: DriveCarPlayReadings.makePhoneFirst(inputs, units: units, link: link, tiles: tiles),
            headline: DriveCarPlayTiles.headline(flow: inputs.flow, link: link, speedSource: inputs.speedSource),
            car: chosenCar,
            assumedCar: namedProfile
        )
    }

    /// The chosen car, unless the adapter has since been set to another kind.
    private static var chosenCar: VehicleSelection? {
        VehicleSelectionStore.shared.selection(matching: OBDBluetoothSession.shared.profile)
    }

    /// Named when only the adapter profile was picked; nil on a new install.
    private static var namedProfile: String? {
        let session = OBDBluetoothSession.shared
        return session.carIsChosen ? session.profile.title : nil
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
    /// Grid home before iOS 26, wrapping full-height cards on iOS 26+. Only one is set.
    private var rootTemplate: CPGridTemplate?
    private var summaryTemplate: CPListTemplate?
    private var readingsTemplate: CPListTemplate?
    private var detailsTemplate: CPListTemplate?
    private var carTemplate: CPListTemplate?
    private var carStep = CarPlayVehiclePicker.Step.home
    private var mapTemplate: CPPointOfInterestTemplate?
    private var mapPins: [CarPlayMap.Pin] = []
    private var mapPublishedAt: Date?
    private var mapCardOpenedAt: Date?
    /// One button per action, kept across refreshes. See `CarPlayMap.Button`.
    private var mapButtons: [CarPlayMap.Button: CPTextButton] = [:]
    private var mapChanges: AnyCancellable?
    private var tabBar: CPTabBarTemplate?
    /// Beside the Map tab while Beckify is guiding.
    private var guideTemplate: CPListTemplate?
    private var guideClock = CarPlayGuidanceClock()
    private var guideChanges: AnyCancellable?
    private var voiceChanges: AnyCancellable?
    private weak var voiceItem: CPListItem?
    private var rootReady = false
    private var routeErrors: AnyCancellable?
    private var listening: Task<Void, Never>?
    /// Held here: the recognizer only keeps a weak hold on it.
    private let listener = PlaceListener()
    /// Opens Apple Maps on the car's screen rather than the phone's.
    private weak var scene: CPTemplateApplicationScene?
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
        scene = templateApplicationScene
        OBDBluetoothSession.shared.addObserver(self)
        OBDBluetoothSession.shared.activate()
        DashboardModel.shared.attach(.carPlay)
        // CarPlay can't show the location prompt — it appears on the
        // iPhone — so ask here. Without this, a session that starts in
        // CarPlay never requests authorization and GPS stays dark.
        // No-ops unless authorization is still .notAsked.
        DashboardModel.shared.sensors.requestLocation()
        publish(force: true)
        // Published values arrive before they are stored, so read them on the
        // next turn of the main queue.
        let map = DriveMapModel.shared
        #if DEBUG
        if DriveLaunchFixture.carPlayDemo { map.runCarPlayDemo() } else { map.connect(to: .shared) }
        #else
        map.connect(to: .shared)
        #endif
        mapChanges = map.$recents.map { _ in () }
            .merge(with: map.$destination.map { _ in () }, map.$routes.map { _ in () }, map.$isRouting.map { _ in () })
            .merge(with: map.$saved.map { _ in () }, map.$phase.map { _ in () })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.updateMap() }
        // Every GPS fix moves the engine; `CarPlayGuidanceClock` decides
        // which of them the car's screen may show.
        guideChanges = map.$engine.map { _ in () }
            .merge(with: map.$phase.map { _ in () }, map.$isRerouting.map { _ in () }, map.$startsWhenRouted.map { _ in () })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.updateGuide() }
        voiceChanges = map.$voiceEnabled.removeDuplicates()
            .sink { [weak self] enabled in self?.updateVoiceItem(enabled: enabled) }
        routeErrors = map.carPlayRouteError
            .receive(on: DispatchQueue.main)
            .sink { [weak self] title in self?.tell([title]) }
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        refreshTimer.cancel()
        OBDBluetoothSession.shared.removeObserver(self)
        DashboardModel.shared.detach(.carPlay)
        self.interfaceController = nil
        rootTemplate = nil
        summaryTemplate = nil
        readingsTemplate = nil
        detailsTemplate = nil
        carTemplate = nil
        carStep = .home
        mapTemplate = nil
        mapPins = []
        mapPublishedAt = nil
        mapCardOpenedAt = nil
        mapButtons = [:]
        mapChanges = nil
        guideChanges = nil
        voiceChanges = nil
        voiceItem = nil
        rootReady = false
        scene = nil
        routeErrors = nil
        guideTemplate = nil
        guideClock = CarPlayGuidanceClock()
        tabBar = nil
        listening?.cancel()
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
        let now = Date()
        let next = [clock.nextCheck(for: surfaces, now: now), guideClock.nextCheck(now: now)].compactMap { $0 }.min() ?? now
        refreshTimer.schedule(at: next) { [weak self] in
            self?.publish(force: false)
            self?.updateMap()
            self?.updateGuide()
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
            let previous = lastHome
            lastHome = snapshot
            clock.mark(.home, at: now)
            updateHome(snapshot, replacing: previous, interfaceController: interfaceController)
        }
        if detailChanged {
            lastDetail = snapshot
            clock.mark(.detail, at: now)
            updateDetail(snapshot)
        }
        armTimer()
    }

    private func updateHome(_ snapshot: CarPlaySnapshot, replacing previous: CarPlaySnapshot?, interfaceController: CPInterfaceController) {
        let tiles = snapshot.tiles
        let headline = snapshot.headline
        let sections = previous?.readings == snapshot.readings ? nil
            : readingSections(snapshot.readings, usedItems: 0, usedSections: 0, linkWhenTruncated: false)
        guard rootTemplate != nil || summaryTemplate != nil else {
            let home = makeHome(tiles: tiles, headline: headline, interfaceController: interfaceController)
            let list = CPListTemplate(title: "All readings", sections: sections ?? [])
            list.tabTitle = "Readings"
            list.tabImage = UIImage(systemName: "list.bullet")
            readingsTemplate = list
            let car = CPListTemplate(title: "Car", sections: carSections(snapshot))
            car.tabTitle = "Car"
            car.tabImage = UIImage(systemName: "car.fill")
            carTemplate = car
            let tabs = CPTabBarTemplate(templates: Array([home, makeMap(), list, car].prefix(Int(CPTabBarTemplate.maximumTabCount))))
            tabBar = tabs
            interfaceController.setRootTemplate(tabs, animated: false) { [weak self] success, _ in
                guard let self, self.tabBar === tabs else { return }
                self.rootReady = success
                self.updateGuide()
            }
            return
        }
        if let rootTemplate, previous?.headline != headline { rootTemplate.updateTitle(headline) }
        if let rootTemplate, previous?.tiles != tiles {
            rootTemplate.updateGridButtons(gridButtons(tiles: tiles, interfaceController: interfaceController))
        }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let summaryTemplate, previous?.tiles != tiles {
            summaryTemplate.updateSections(summarySections(tiles: tiles, interfaceController: interfaceController))
        }
        #endif
        if let sections { readingsTemplate?.updateSections(sections) }
        if previous?.car != snapshot.car || previous?.assumedCar != snapshot.assumedCar {
            carTemplate?.updateSections(carSections(snapshot))
        }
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
                sections: summarySections(tiles: tiles, interfaceController: interfaceController)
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
        interfaceController: CPInterfaceController
    ) -> [CPListSection] {
        guard !tiles.isEmpty else {
            return [CPListSection(items: [CPListItem(
                text: "Waiting for a reading",
                detailText: "Allow location on your iPhone, or connect the adapter",
                image: UIImage(systemName: "location.slash")
            )])]
        }
        let scale = interfaceController.carTraitCollection.displayScale
        let size = CPListImageRowItemCardElement.maximumFullHeightImageSize
        // iOS 26.0–26.3 can't take an accessibility label, so each card gets a
        // short visible caption and the artwork leaves room for it.
        let needsCaption = !Self.hasElementAccessibilityLabel
        let cards = CarPlayCardFace.driverOrder(tiles).map { tile in
            let card = CPListImageRowItemCardElement(
                image: CarPlayTileRenderer.cardImage(tile, size: size, scale: scale, reserveCaption: needsCaption),
                showsImageFullHeight: true,
                title: needsCaption ? tile.spoken : nil,
                subtitle: nil,
                tintColor: nil
            )
            if #available(iOS 26.4, *) {
                card.accessibilityLabel = Self.spokenCard(tile)
            }
            return (card, tile.kind)
        }
        return [CPListSection(items: gaugeCardRows(cards: cards) { [weak self] kind in
            self?.showGauge(kind)
        })]
    }

    /// Every card in one row that may wrap: CarPlay breaks the line at the
    /// display's real width, which the app has no reliable way to know. See
    /// `CarPlayCardPacking` for the head-unit photo that settled this.
    @available(iOS 26.0, *)
    private func gaugeCardRows(
        cards: [(CPListImageRowItemCardElement, DriveCarPlayTile.Kind)],
        onSelect: @escaping (DriveCarPlayTile.Kind) -> Void
    ) -> [CPListImageRowItem] {
        let chunks = CarPlayCardPacking.rows(
            count: cards.count,
            maxRows: Int(CPListTemplate.maximumItemCount),
            systemCap: Int(CPMaximumNumberOfGridImages)
        )
        var rows: [CPListImageRowItem] = []
        var start = 0
        for chunk in chunks {
            let slice = Array(cards[start..<(start + chunk)])
            let row = CPListImageRowItem(
                text: nil,
                cardElements: slice.map(\.0),
                allowsMultipleLines: true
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
        if tile.value == DriveCarPlayTiles.missing, !tile.note.isEmpty {
            return tile.spoken + ". " + tile.note
        }
        let extras = tile.readouts
            .filter { $0.value != DriveCarPlayTiles.missing }
            .map { "\($0.label.capitalized) \($0.value)" }
            .joined(separator: ", ")
        return extras.isEmpty ? tile.spoken : "\(tile.spoken). \(extras)."
    }

    // MARK: Gauge detail

    /// iOS 26+ opens the tapped gauge's own readings (average, top speed and
    /// so on) as CarPlay list rows, which are larger and clearer than text
    /// drawn on a card, with every other reading below. Earlier iOS opens the
    /// full text list.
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
            let sections = gaugeSections(tiles: snapshot.tiles, readings: snapshot.readings, focus: kind)
            let template = CPListTemplate(title: snapshot.tiles.first { $0.kind == kind }?.title ?? "Gauges", sections: sections)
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
            gaugeTemplate.updateSections(gaugeSections(tiles: tiles, readings: readings, focus: gaugeFocus))
        }
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private func gaugeSections(
        tiles: [DriveCarPlayTile],
        readings: [DriveCarPlayReadingSection],
        focus: DriveCarPlayTile.Kind
    ) -> [CPListSection] {
        // The reading can drop out while its screen is open.
        guard let tile = tiles.first(where: { $0.kind == focus }) else {
            return [CPListSection(items: [CPListItem(text: "No reading right now", detailText: nil)])]
                + readingSections(readings, usedItems: 1, usedSections: 1, linkWhenTruncated: true)
        }
        let image = UIImage(systemName: tile.symbol)?
            .withTintColor(UIColor(VFDStyle.valueColor(tile)), renderingMode: .alwaysOriginal)
        let rows = [CPListItem(text: tile.spoken, detailText: tile.note.isEmpty ? nil : tile.note, image: image)]
            + tile.readouts.filter { $0.value != DriveCarPlayTiles.missing }.map {
                CPListItem(text: "\($0.label): \($0.value)", detailText: nil)
            }
        return [CPListSection(items: rows)]
            + readingSections(readings, usedItems: rows.count, usedSections: 1, linkWhenTruncated: true)
    }
    #endif

    // MARK: Map

    /// Apple's own map with the destination and recent places pinned. A
    /// driving-task app may not draw its route here. Go starts Beckify's own
    /// directions, and Apple Maps can take the trip instead.
    private func makeMap() -> CPPointOfInterestTemplate {
        mapPins = currentPins()
        mapPublishedAt = Date()
        mapCardOpenedAt = Self.preselected == NSNotFound ? nil : Date()
        let template = CPPointOfInterestTemplate(
            title: mapTitle(mapPins),
            pointsOfInterest: mapPins.map(pointOfInterest),
            selectedIndex: Self.preselected
        )
        template.pointOfInterestDelegate = self
        template.tabTitle = "Map"
        template.tabImage = UIImage(systemName: "map.fill")
        mapTemplate = template
        return template
    }

    private func updateMap() {
        guard let mapTemplate else { return }
        let pins = currentPins()
        let title = mapTitle(pins)
        if mapTemplate.title != title { mapTemplate.title = title }
        guard pins != mapPins else { return }
        // Times and charge move on their own; places and routes change only
        // when the driver picks something.
        let placesChanged = pins.map(buttonActions) != mapPins.map(buttonActions)
        let now = Date()
        guard CarPlayMap.shouldPublish(since: mapPublishedAt, now: now, placesChanged: placesChanged, cardOpened: mapCardOpenedAt) else { return }
        // `selectedIndex` never learns which card the driver opened, so a
        // routine refresh opens none rather than the wrong one.
        let selected = placesChanged ? Self.preselected : NSNotFound
        mapPins = pins
        mapPublishedAt = now
        mapCardOpenedAt = selected == NSNotFound ? nil : now
        let wanted = Set(pins.flatMap(buttonActions))
        mapButtons = mapButtons.filter { wanted.contains($0.key) }
        mapTemplate.setPointsOfInterest(pins.map(pointOfInterest), selectedIndex: selected)
    }

    private func buttonActions(_ pin: CarPlayMap.Pin) -> [CarPlayMap.Button] {
        pin.buttons(canCompare: Self.canSendRoute)
    }

    private func currentPins() -> [CarPlayMap.Pin] {
        let map = DriveMapModel.shared
        return CarPlayMap.pins(
            current: map.destination,
            recents: map.recents,
            routes: Self.canSendRoute ? map.carPlayRoutes : [],
            isGuiding: map.phase == .guiding,
            car: DashboardModel.shared.sensors.coordinate.map { NavCoordinate(latitude: $0.latitude, longitude: $0.longitude) },
            note: map.carPlayNote,
            saved: map.saved,
            canSpeak: PlaceListener.isSupported
        )
    }

    /// A destination that is already set opens ready to start. During the
    /// trip the card would only cover the map.
    private static var preselected: Int {
        let map = DriveMapModel.shared
        return map.destination == nil || map.phase == .guiding || map.phase == .arrived ? NSNotFound : 0
    }

    /// Apple Maps takes a route's via point from iOS 18.4.
    private static var canSendRoute: Bool {
        if #available(iOS 18.4, *) { return true }
        return false
    }

    private func mapTitle(_ pins: [CarPlayMap.Pin]) -> String {
        CarPlayMap.title(pins, isRouting: DriveMapModel.shared.isRouting)
    }

    private func pointOfInterest(_ pin: CarPlayMap.Pin) -> CPPointOfInterest {
        let coordinate = CLLocationCoordinate2D(latitude: pin.coordinate.latitude, longitude: pin.coordinate.longitude)
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = pin.title
        let point = CPPointOfInterest(
            location: item,
            title: pin.title,
            subtitle: pin.subtitle.isEmpty ? nil : pin.subtitle,
            summary: pin.note.isEmpty ? nil : pin.note,
            detailTitle: nil,
            detailSubtitle: nil,
            detailSummary: nil,
            pinImage: nil
        )
        let buttons = buttonActions(pin).map(mapButton)
        point.primaryButton = buttons.first
        point.secondaryButton = buttons.dropFirst().first
        return point
    }

    private func mapButton(_ action: CarPlayMap.Button) -> CPTextButton {
        if let kept = mapButtons[action] { return kept }
        let map = DriveMapModel.shared
        let button: CPTextButton
        switch action {
        case .go(let place, let routeID):
            button = CPTextButton(title: "Go", textStyle: .confirm) { _ in map.go(to: place, routeID: routeID) }
        case .compare(let place):
            button = CPTextButton(title: "Compare routes", textStyle: .normal) { _ in map.choose(recent: place, fromCar: true) }
        case .appleMaps(let place, let via):
            button = CPTextButton(title: "Apple Maps", textStyle: .normal) { [weak self] _ in self?.openDirections(to: place, via: via) }
        case .end:
            button = CPTextButton(title: "End directions", textStyle: .cancel) { _ in map.endGuidance() }
        case .speak:
            button = CPTextButton(title: "Speak", textStyle: .confirm) { [weak self] _ in self?.askForPlace() }
        }
        mapButtons[action] = button
        return button
    }

    private func openDirections(to destination: MapDestination, via: NavCoordinate?) {
        guard let scene, let url = via.flatMap(destination.directionsURL(via:)) ?? destination.directionsURL else { return }
        scene.open(url, options: nil) { [weak self] opened in
            DispatchQueue.main.async {
                if opened {
                    DriveMapModel.shared.handedOffToMaps()
                } else {
                    self?.tell(["Apple Maps didn't open"])
                }
            }
        }
    }

    private func tell(_ titles: [String]) {
        let ok = CPAlertAction(title: "OK", style: .default) { [weak self] _ in
            self?.interfaceController?.dismissTemplate(animated: true) { _, _ in }
        }
        interfaceController?.presentTemplate(CPAlertTemplate(titleVariants: titles, actions: [ok]), animated: true) { _, _ in }
    }

    // MARK: Directions

    /// The next turn and its distance, beside the Map tab while guiding.
    private func updateGuide() {
        guard rootReady, let tabBar, let mapTemplate else { return }
        let map = DriveMapModel.shared
        let now = Date()
        if !map.startsWhenRouted && map.phase != .guiding && map.phase != .arrived {
            guard let guide = guideTemplate else { return }
            guideTemplate = nil
            guideClock = CarPlayGuidanceClock()
            let wasShowing = tabBar.selectedTemplate === guide
            let hasMap = tabBar.templates.contains { $0 === mapTemplate }
            tabBar.updateTemplates(tabBar.templates.compactMap { $0 !== guide ? $0 : hasMap ? nil : mapTemplate })
            if wasShowing { tabBar.select(mapTemplate) }
            return
        }
        guard guideClock.shouldPrepare(findingRoute: map.startsWhenRouted, now: now),
              let screen = map.carPlayGuidance,
              let shown = guideClock.publish(screen, now: now) else { return }
        // Wake when the next change may show. GPS stops asking on arrival.
        armTimer()
        let sections = guideSections(shown)
        if let guideTemplate {
            guideTemplate.updateSections(sections)
            return
        }
        let guide = CPListTemplate(title: "Turns", sections: sections)
        guide.tabTitle = "Turns"
        guide.tabImage = UIImage(systemName: "arrow.triangle.turn.up.right.diamond.fill")
        guideTemplate = guide
        // The map stays. Only a car that allows no fifth tab gives up its place.
        let hasRoom = tabBar.templates.count < CPTabBarTemplate.maximumTabCount
        tabBar.updateTemplates(tabBar.templates.flatMap { $0 !== mapTemplate ? [$0] : hasRoom ? [guide, $0] : [guide] })
        // The driver just started the trip, so show it.
        tabBar.select(guide)
    }

    private func guideSections(_ screen: CarPlayGuidance) -> [CPListSection] {
        func item(_ title: String, _ detail: String, _ symbol: String, _ action: (() -> Void)? = nil) -> CPListItem {
            let item = CPListItem(
                text: title, detailText: detail.isEmpty ? nil : detail,
                image: UIImage(systemName: symbol)?.withTintColor(UIColor(DriveTheme.accent), renderingMode: .alwaysOriginal)
            )
            if let action {
                item.handler = { _, completion in
                    action()
                    completion()
                }
            }
            return item
        }
        let map = DriveMapModel.shared
        let destination = map.destination
        let plan = screen.items(limit: Int(CPListTemplate.maximumItemCount), canOpenMaps: destination != nil)
        var items: [CPListTemplateItem] = []
        voiceItem = nil
        for entry in plan {
            switch entry {
            case .information(let row):
                items.append(item(row.title, row.detail, row.symbol))
            case .gauges:
                items += readingItems(screen.readings)
            case .voice:
                let voice = item("", "", "speaker.wave.2.fill") { map.voiceEnabled.toggle() }
                voiceItem = voice
                updateVoiceItem(enabled: map.voiceEnabled)
                items.append(voice)
            case .done:
                items.append(item("Done", "", "checkmark.circle.fill") { map.dismissArrival() })
            case .cancel:
                items.append(item("Cancel", "", "xmark.circle.fill") { map.cancelPlanning() })
            case .end:
                items.append(item("End directions", "", "xmark.circle.fill") {
                    if map.phase == .arrived { map.dismissArrival() } else { map.endGuidance() }
                })
            case .appleMaps:
                items.append(item("Use Apple Maps instead", "", "map.fill") { [weak self] in
                    if let destination { self?.openDirections(to: destination, via: nil) }
                })
            }
        }
        return [CPListSection(items: items)]
    }

    // Changing voice is a direct tap on either screen. Update only this
    // control, without refreshing the readings or moving their deadline.
    private func updateVoiceItem(enabled: Bool) {
        voiceItem?.setText(enabled ? "Mute directions" : "Unmute directions")
        voiceItem?.setImage(UIImage(systemName: enabled ? "speaker.slash.fill" : "speaker.wave.2.fill"))
    }

    /// The driver's map readings as one row of small tiles. Before iOS 26,
    /// CarPlay has no such tile, so they are a line of text.
    private func readingItems(_ readings: [CarPlayGuidance.Reading]) -> [CPListTemplateItem] {
        guard !readings.isEmpty else { return [] }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let tiles = readings.map { reading in
                CPListImageRowItemCondensedElement(
                    image: CarPlayTileRenderer.symbolImage(reading.symbol, size: CPListImageRowItemCondensedElement.maximumImageSize),
                    imageShape: .roundedRectangle, title: reading.value, subtitle: reading.name, accessorySymbolName: nil
                )
            }
            let row = CPListImageRowItem(text: nil, condensedElements: tiles, allowsMultipleLines: true)
            let kinds = readings.map(\.kind)
            row.listImageRowHandler = { [weak self] _, index, completion in
                if kinds.indices.contains(index) { self?.showGauge(kinds[index]) }
                completion()
            }
            return [row]
        }
        #endif
        return [CPListItem(
            text: readings.map(\.value).joined(separator: "  ·  "),
            detailText: readings.map(\.name).joined(separator: "  ·  "),
            image: UIImage(systemName: "gauge.with.dots.needle.67percent")
        )]
    }

    // MARK: Saying an address

    /// A driving-task app may not show a keyboard search in the car, so the
    /// driver says the place and picks from what Apple Maps finds.
    private func askForPlace() {
        guard listening == nil else { return }
        switch PlaceListener.access {
        case .denied:
            tell(["Turn on Microphone and Speech Recognition for Beckify in iPhone Settings", "Turn on the microphone in iPhone Settings"])
        case .notAsked:
            tell(["When parked, allow the microphone on your iPhone, then try again", "Allow the microphone on your iPhone"])
            Task { _ = await PlaceListener.requestAccess() }
        case .allowed:
            listening = Task { [weak self] in
                await self?.listenForPlace()
                self?.listening = nil
            }
        }
    }

    private func listenForPlace() async {
        guard let interfaceController else { return }
        let screen = voiceScreen()
        guard (try? await interfaceController.presentTemplate(screen, animated: true)) == true else { return }
        let map = DriveMapModel.shared
        map.isListening = true
        let heard = try? await listener.listen()
        map.isListening = false
        // Cancel, or the car going away, has already closed the screen.
        guard !Task.isCancelled else { return }
        var found: [MapDestination]?
        let meant = heard.map { SpokenPlace.interpret($0, saved: map.saved) }
        if case .search(let words) = meant {
            screen.activateVoiceControlState(withIdentifier: "searching")
            found = try? await map.places(matching: words)
            guard !Task.isCancelled else { return }
        }
        _ = try? await interfaceController.dismissTemplate(animated: true)
        guard !Task.isCancelled else { return }
        switch meant {
        case nil: tell(["The microphone isn't available right now", "Microphone unavailable"])
        case .nothing: tell(["I didn't hear a place. Try again.", "Didn't hear a place"])
        case .notSet(let slot): tell(["Set \(slot.rawValue) on your iPhone first", "\(slot.rawValue) isn't set"])
        case .place(let place): map.choose(recent: place, fromCar: true)
        case .search(let words):
            guard let found else { return tell(["Couldn't search. Check your connection.", "Couldn't search"]) }
            guard !found.isEmpty else { return tell(["Nothing found for “\(words)”", "Nothing found"]) }
            offer(found, for: words)
        }
    }

    private func voiceScreen() -> CPVoiceControlTemplate {
        func symbol(_ name: String) -> UIImage? {
            UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 70))?
                .withTintColor(UIColor(DriveTheme.accent), renderingMode: .alwaysOriginal)
        }
        let states = [
            CPVoiceControlState(identifier: "listening", titleVariants: ["Say an address or a place", "Where to?"],
                                image: symbol("mic.fill"), repeats: false),
            CPVoiceControlState(identifier: "searching", titleVariants: ["Searching…"],
                                image: symbol("magnifyingglass"), repeats: false),
        ]
        // Older Xcodes, still used by some checks, do not know these buttons.
        #if compiler(>=6.3)
        if #available(iOS 26.4, *), let close = symbol("xmark") {
            for state in states {
                let cancel = CPButton(image: close) { [weak self] _ in
                    self?.listening?.cancel()
                    self?.interfaceController?.dismissTemplate(animated: true) { _, _ in }
                }
                cancel.title = "Cancel"
                state.actionButtons = [cancel]
            }
        }
        #endif
        return CPVoiceControlTemplate(voiceControlStates: states)
    }

    private func offer(_ places: [MapDestination], for words: String) {
        guard let interfaceController else { return }
        let here = DashboardModel.shared.sensors.coordinate.map { NavCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
        let units = DriveUnitPreference.region
        let items = places.prefix(min(6, Int(CPListTemplate.maximumItemCount))).map { place in
            let away = here.map {
                let distance = units.distance(fromKilometers: NavGeometry.distanceMeters(from: $0, to: place.coordinate) / 1_000)
                return "\(String(format: "%.1f", distance)) \(units.distanceLabel)"
            }
            let item = CPListItem(
                text: place.name, detailText: [away, place.address].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                image: UIImage(systemName: "mappin.circle.fill")?.withTintColor(UIColor(DriveTheme.accent), renderingMode: .alwaysOriginal)
            )
            item.handler = { _, completion in
                // Back on the map, the place opens ready to start.
                DriveMapModel.shared.choose(recent: place, fromCar: true)
                interfaceController.popToRootTemplate(animated: true) { _, _ in completion() }
            }
            return item
        }
        let list = CPListTemplate(title: "“\(words)”", sections: [CPListSection(items: Array(items))])
        interfaceController.pushTemplate(list, animated: true) { _, _ in }
    }

    // MARK: Car

    /// The Car tab at its current step. It changes in place rather than
    /// opening screens, because CarPlay limits how many an app may stack.
    private func carSections(_ snapshot: CarPlaySnapshot) -> [CPListSection] {
        let rows = CarPlayVehiclePicker.rows(
            carStep, current: snapshot.car, assumed: snapshot.assumedCar,
            recents: VehicleSelectionStore.shared.recents, limit: Int(CPListTemplate.maximumItemCount)
        )
        return [CPListSection(items: rows.map(carItem))]
    }

    private func carItem(_ row: CarPlayVehiclePicker.Row) -> CPListItem {
        let item = CPListItem(
            text: row.title,
            detailText: row.detail.isEmpty ? nil : row.detail,
            image: UIImage(systemName: row.isCurrent ? "checkmark.circle.fill" : row.symbol)?
                .withTintColor(UIColor(DriveTheme.accent), renderingMode: .alwaysOriginal)
        )
        guard let action = row.action else { return item }
        if case .open = action, row.title != "Back" { item.accessoryType = .disclosureIndicator }
        item.handler = { [weak self] _, completion in
            self?.carTapped(action)
            completion()
        }
        return item
    }

    private func carTapped(_ action: CarPlayVehiclePicker.Action) {
        switch action {
        case .open(let step):
            carStep = step
        case .choose(let selection):
            DashboardModel.shared.choose(selection)
            carStep = .home
            // The other tabs are still showing the last car's figures.
            publish(force: true)
        }
        carTemplate?.updateSections(carSections(.current()))
    }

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

extension CarPlaySceneDelegate: CPPointOfInterestTemplateDelegate {
    func pointOfInterestTemplate(_ template: CPPointOfInterestTemplate, didChangeMapRegion region: MKCoordinateRegion) {}

    func pointOfInterestTemplate(_ template: CPPointOfInterestTemplate, didSelectPointOfInterest pointOfInterest: CPPointOfInterest) {
        mapCardOpenedAt = Date()
    }
}

/// CarPlay Dashboard shortcuts. Same 10-second cadence as the main scene.
final class CarPlayDashboardSceneDelegate: UIResponder, CPTemplateApplicationDashboardSceneDelegate, OBDSessionObserving {
    private var dashboardController: CPDashboardController?
    private enum Surface { case shortcuts }
    private var clock = CarPlayPublishClock<Surface>()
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
        guard force || shown != lastShown else { return }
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
    /// Numbers behind the CarPlay gauge tiles, from the shared dashboard model.
    static func tileInputs() -> DriveCarPlayTileInputs {
        #if DEBUG
        if DriveLaunchFixture.carPlayDemo { return MainActor.assumeIsolated { tileInputs(from: MapFixtureView.carPlayDemo) } }
        #endif
        return tileInputs(from: DashboardModel.shared)
    }

    /// Same inputs from a specific model — the phone dashboard builds its
    /// phone-first tiles from its own model rather than the shared one
    /// (they differ in previews and fixtures).
    static func tileInputs(from model: DashboardModel) -> DriveCarPlayTileInputs {
        let speed = model.liveSpeed
        let energy = model.insights.energy
        // The phone can badge a last-known reading as stale. The car's
        // compact tiles cannot, so gate both the source and its estimates.
        let charge = model.liveReading(.displayedSocPercent)
        let fuel = model.liveReading(.fuelLevelPercent)
        let amps = model.liveReading(.hvCurrentAmps)
        let electricRange = charge == nil ? nil : model.planningRangeMiles
        let fuelRange = fuel == nil ? nil : model.fuelRangeMiles
        let band = charge == nil ? nil : model.rangeBandMiles
        return DriveCarPlayTileInputs(
            layout: model.layout,
            socPercent: charge,
            powerKW: model.livePackKW,
            peakPowerKW: model.insights.peakPowerKW,
            flow: amps == nil ? nil : model.flow,
            speedKph: speed?.kph,
            speedSource: speed?.source.rawValue,
            // Charge when the car reports it, else fuel.
            rangeMiles: electricRange ?? fuelRange,
            weatherRangeMiles: electricRange == nil ? nil : model.weatherAdjustment?.adjustedMiles,
            // Same figure range uses: typed, else measured this trip, else the profile default.
            whPerMile: model.effectivePlanning.inputs.whPerMile,
            packTempC: model.liveReading(.packTempC),
            rpm: model.liveReading(.rpm),
            coolantC: model.liveReading(.coolantC),
            fuelPercent: fuel,
            moduleVolts: model.liveReading(.moduleVolts),
            ambientC: model.liveReading(.ambientC),
            hvCurrentAmps: amps,
            torqueNm: amps != nil && model.liveReading(.speedKph) != nil ? model.torqueNm : nil,
            tripKm: model.trip.startedAt == nil
                ? (model.insights.gpsTrip.distanceKilometers > 0 ? model.insights.gpsTrip.distanceKilometers : nil)
                : model.trip.distanceKilometers,
            maxSpeedKph: model.trip.maxSpeedKph ?? model.insights.gpsTrip.maxSpeedKph,
            avgSpeedKph: model.trip.averageMovingSpeedKph ?? model.insights.gpsTrip.averageMovingSpeedKph,
            regenKWh: energy.isEmpty ? nil : energy.regenKWh,
            netKWh: energy.isEmpty ? nil : energy.netKWh,
            regenScore: model.insights.regen.score,
            motorTempC: model.liveReading(.motorTempC),
            // Fuel range always rests on the chosen vehicle's published figures.
            planningUsesDefaults: electricRange != nil
                ? model.effectivePlanning.usesDefaults
                : fuelRange != nil,
            // Efficiency provenance on its own (Codex P2 on #552): the
            // best-range-speed tile calibrates from the Wh/mi whenever the
            // Wh/mi itself is typed or measured, even when the pack size
            // still comes from the profile defaults.
            efficiencyUsesDefaults: model.effectivePlanning.whPerMileUsesDefaults,
            rangeLowMiles: band?.low,
            rangeHighMiles: band?.high,
            driveSkillScore: model.insights.skill.score,
            driveSkillTier: model.insights.skill.tier?.title,
            harshBrakes: model.insights.skill.harshBrakes,
            harshAccels: model.insights.skill.harshAccels,
            hardCorners: model.insights.skill.hardCorners,
            weatherRangeHint: model.layout == .ev && charge == nil ? "No charge data" : model.weatherRangeHint,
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
            engineLoadPercent: model.liveReading(.engineLoadPercent),
            throttlePercent: model.liveReading(.throttlePercent),
            remainingLifePercent: model.layout == .ev
                ? model.liveReading(.hybridRemainingLifeHDPercent)
                : model.liveReading(.hybridRemainingLifePercent),
            capacityAh: model.liveReading(.capacityAh),
            // The shared 0–60 timer, snapshotted with the model's clock —
            // the same pairing the phone card renders.
            zeroToSixty: model.insights.zeroToSixty,
            zeroToSixtyNow: model.now,
            cabinAir: model.cabinAir.glance(now: model.now),
            milesPerGallon: model.drivingMPG,
            tankGallons: model.tankGallons
        )
    }
}
