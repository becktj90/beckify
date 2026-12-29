import BeckifyMath
import Combine
import Foundation
import MapKit
import UIKit

extension NavRoutePlan {
    /// Total length of the drawn line, meters.
    var totalDistanceMeters: Double {
        NavGeometry.cumulativeLengths(of: points).last ?? 0
    }
}

/// One calculated route: MapKit's route plus the engine-ready plan built
/// from it, so guidance later consumes exactly what routing produced.
struct MapRoute: Identifiable {
    let id: Int
    let route: MKRoute
    let plan: NavRoutePlan

    /// Short via-summary for the route list ("Via I-95"), from MapKit.
    var summary: String {
        route.name.isEmpty ? "Route \(id + 1)" : "Via \(route.name)"
    }
}

/// State and logic for Beckify Map: destination search (MKLocalSearch),
/// routing (MKDirections with alternates), route selection, and — in the
/// guidance layer — the NavigationEngine bridge. MapKit types live here
/// and in the views; all maneuver math stays in BeckifyMath.
@MainActor
final class DriveMapModel: ObservableObject {
    /// One route for the whole app, so the phone and CarPlay agree on it.
    static let shared = DriveMapModel()

    enum Phase: Equatable {
        case browsing
        case planning
        case guiding
        case arrived
    }

    @Published private(set) var phase: Phase = .browsing {
        didSet { if phase != oldValue { updateGuidanceSession() } }
    }
    @Published var followsUser = true
    @Published var showingSearch = false
    @Published var showingSteps = false

    // Search
    @Published var searchQuery = "" {
        didSet { completer.queryFragment = searchQuery }
    }
    @Published private(set) var completions: [MKLocalSearchCompletion] = []

    // Routing
    @Published private(set) var routes: [MapRoute] = [] {
        // Here so a reroute can never be offered with the old routes' points.
        didSet { viaPoints = Self.viaPoints(for: routes) }
    }
    @Published private(set) var selectedRouteID: Int?
    /// Where each route leaves the others, found once per set of routes.
    private var viaPoints: [Int: NavCoordinate] = [:]
    /// Set while guiding on a route picked to save energy, so leaving it
    /// finds the most efficient way back and not just the fastest.
    private var guidingForEfficiency = false
    @Published private(set) var destinationName: String?
    @Published private(set) var isRouting = false
    @Published var routeError: String?
    let carPlayRouteError = PassthroughSubject<String, Never>()
    @Published var saveError: String?
    private(set) var routeErrorTitle = "No route found"
    private var destinationItem: MKMapItem?
    /// Set when the driver pressed Go in the car before the route was known.
    @Published private(set) var startsWhenRouted = false
    /// Where the driver is going, in the form CarPlay and recents use.
    @Published private(set) var destination: MapDestination?
    /// Places routed to before, newest first. In memory only: the
    /// privacy policy promises that these are not saved.
    @Published private(set) var recents: [MapDestination] = []
    /// Home, Work and others the driver saved on purpose. Kept on this phone.
    @Published private(set) var saved = DriveMapModel.loadSaved()
    /// Set while the search is picking an address to save, not to drive to.
    @Published var savingAs: SavedPlaces.Slot? {
        didSet { saveTask?.cancel() }
    }
    private var saveTask: Task<Void, Never>?
    private static let savedKey = "beckify.drive.savedPlaces.v1"
    private var currentCoordinate: DriveGeoPoint?
    /// Bumped on every successful route calculation so the map redraws even
    /// when the new alternatives reuse the same IDs and selection.
    @Published private(set) var routeRevision = 0

    // Guidance
    @Published private(set) var engine: NavigationEngine?
    @Published private(set) var isRerouting = false
    @Published var voiceEnabled = true {
        didSet { if !voiceEnabled { voice.stop() } }
    }
    /// Directions wait while the driver is saying an address, or the
    /// microphone would hear them.
    var isListening = false {
        didSet { if isListening { voice.stop() } }
    }
    /// The route actually being guided (a re-route replaces it).
    private var guidedRoute: MapRoute?
    private var rerouteTask: Task<Void, Never>?
    private var rerouteRetryAt: Date?
    private let voice = VoiceGuidance()
    /// Keeps the driver company between directions, for one guided trip.
    private var coDriver: CoDriverSession?

    /// The driver's units, for spoken distances. Read when needed: a trip
    /// started in the car may never open the phone's map.
    private var units: DriveUnitPreference { DashboardPreferences.shared.units }

    private let completer: MKLocalSearchCompleter
    private var completerDelegate: CompleterDelegate?
    private var directions: MKDirections?
    private var routingTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var activeSearch: MKLocalSearch?
    private var searchGeneration = 0

    init() {
        completer = MKLocalSearchCompleter()
        completer.resultTypes = [.address, .pointOfInterest, .query]
        completerDelegate = CompleterDelegate { [weak self] results in
            self?.completions = results
        }
        completer.delegate = completerDelegate
    }

    // MARK: Inputs

    private weak var dashboard: DashboardModel?
    private var fixes: AnyCancellable?

    /// Take GPS fixes straight from the sensor store. They used to arrive
    /// through the Map view, so guidance stopped whenever that view was not
    /// on screen.
    func connect(to dashboard: DashboardModel) {
        guard self.dashboard !== dashboard else { return }
        self.dashboard = dashboard
        fixes = dashboard.sensors.$coordinate
            .dropFirst()
            .removeDuplicates()
            .compactMap { $0 }
            .sink { [weak self] coordinate in
                // CLLocationManager was created on the main thread, so its
                // fixes are delivered there.
                MainActor.assumeIsolated { self?.locationUpdated(coordinate) }
            }
        updateGuidanceSession()
    }

    /// While a route is being guided, keep the sensors running whichever tab
    /// is showing, and keep the screen from locking mid-route. Both end with
    /// the guidance.
    private func updateGuidanceSession() {
        guard let dashboard else { return }
        let guiding = phase == .guiding
        if guiding {
            dashboard.attach(.guidance)
        } else {
            dashboard.detach(.guidance)
        }
        UIApplication.shared.isIdleTimerDisabled = guiding
        dashboard.cabinAir.isGuiding = guiding
        if !guiding { dashboard.cabinAir.tunnelAheadMeters = nil }
    }

    /// Every GPS fix the sensor store publishes lands here (about 1 Hz
    /// while driving). It biases search, and during guidance it feeds the
    /// NavigationEngine and drives prompts and re-routing.
    func locationUpdated(_ coordinate: DriveGeoPoint) {
        currentCoordinate = coordinate
        completer.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude),
            span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)
        )
        guard phase == .guiding, var activeEngine = engine else { return }
        let prompts = activeEngine.update(
            coordinate: NavCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        )
        engine = activeEngine
        dashboard?.cabinAir.tunnelAheadMeters = activeEngine.tunnelAheadMeters
        for prompt in prompts {
            handle(prompt)
        }
        if activeEngine.phase == .arrived {
            phase = .arrived
        } else if activeEngine.phase == .offRoute, !isRerouting,
                  let retryAt = rerouteRetryAt, Date() >= retryAt {
            rerouteRetryAt = nil
            startReroute()
        }
        if phase == .guiding, voiceEnabled, !isListening, let dashboard {
            coDriver?.tick(engine: activeEngine, isRerouting: isRerouting, check: tripCheck, dashboard: dashboard, units: units)
        }
    }

    // MARK: Guidance

    func startGuidance() {
        guard let route = selectedRoute else { return }
        guidedRoute = route
        let insight = routeInsights.first { $0.id == route.id }
        guidingForEfficiency = insight.map { $0.isMostEfficient && !$0.isFastest } ?? false
        engine = NavigationEngine(route: route.plan)
        coDriver = CoDriverSession(voice: voice)
        phase = .guiding
        followsUser = true
        announceDeparture()
    }

    private func announceDeparture() {
        speak("Starting route to \(destinationName ?? "your destination").", priority: .notice,
              as: .departure(instruction: engine?.route.steps.first?.instructions))
    }

    func endGuidance() {
        engine = nil
        coDriver = nil
        guidedRoute = nil
        isRerouting = false
        rerouteRetryAt = nil
        rerouteTask?.cancel()
        voice.stop()
        phase = routes.isEmpty ? .browsing : .planning
    }

    func dismissArrival() {
        engine = nil
        guidedRoute = nil
        voice.stop()
        cancelPlanning()
    }

    private func handle(_ prompt: NavigationEngine.Prompt) {
        guard let plan = engine?.route else { return }
        switch prompt {
        case .announce(let stepIndex, let bandMeters):
            guard plan.steps.indices.contains(stepIndex) else { return }
            let distance = NavSpokenDistance(meters: bandMeters, speedUnit: units.speed)
            let instruction = plan.steps[stepIndex].instructions
            speak("In \(distance.text), \(instruction)", priority: .advance,
                  as: .maneuver(instruction: instruction, distance: distance))
        case .maneuverNow(let stepIndex):
            // The final step's instruction is the arrival itself; the
            // .arrived prompt speaks it, so don't say it twice.
            guard plan.steps.indices.contains(stepIndex), stepIndex < plan.steps.count - 1 else { return }
            let instruction = plan.steps[stepIndex].instructions
            speak(instruction, priority: .urgent, as: .maneuver(instruction: instruction, distance: nil))
        case .offRoute:
            coDriver?.rerouted(from: engine)
            speak("Re-routing", priority: .urgent, as: (coDriver?.reroutes ?? 0) > 2 ? .offRouteAgain : .offRoute)
            startReroute()
        case .arrived:
            speak(destinationName.map { "You've arrived at \($0)." } ?? "You've arrived.", priority: .notice,
                  as: .arrival(
                    instruction: plan.steps.last?.instructions,
                    signOff: coDriver?.signOff(destination: destinationName, score: dashboard?.insights.skill.rideScore) ?? "arrival"
                  ))
        }
    }

    private func startReroute() {
        guard !isRerouting, let destinationItem else { return }
        isRerouting = true
        rerouteTask?.cancel()
        rerouteTask = Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await self.requestRoutes(to: destinationItem)
                if Task.isCancelled { return }
                let built = response.routes.enumerated().map { index, route in
                    MapRoute(id: index, route: route, plan: Self.plan(for: route))
                }
                let efficient = self.guidingForEfficiency
                    ? self.insights(for: built).first(where: \.isMostEfficient)?.id : nil
                guard let first = built.first(where: { $0.id == efficient }) ?? built.first else {
                    self.isRerouting = false
                    self.rerouteRetryAt = Date().addingTimeInterval(15)
                    return
                }
                self.routes = built
                self.selectedRouteID = first.id
                self.guidedRoute = first
                self.engine = NavigationEngine(route: first.plan)
                self.routeRevision += 1
                self.isRerouting = false
            } catch {
                if Task.isCancelled { return }
                self.isRerouting = false
                // The engine stays off-route; retry shortly rather than
                // spinning against a dead connection.
                self.rerouteRetryAt = Date().addingTimeInterval(15)
            }
        }
    }

    private func speak(_ text: String, priority: NavVoicePriority, as announcement: NavAnnouncement) {
        guard voiceEnabled, !isListening else { return }
        coDriver?.promptSpoken()
        voice.speak(text, priority: priority, as: announcement)
    }

    // MARK: Search

    /// Resolve a tapped completion to a place, then route to it, or save it
    /// when the search was opened to set Home or Work.
    func choose(completion: MKLocalSearchCompletion) {
        if let slot = savingAs {
            save(completion, as: slot)
            return
        }
        showingSearch = false
        searchGeneration += 1
        let generation = searchGeneration
        searchTask?.cancel()
        activeSearch?.cancel()
        startsWhenRouted = false
        // Show progress from the tap, not only once the place is resolved.
        routingTask?.cancel()
        isRouting = true
        let request = MKLocalSearch.Request(completion: completion)
        let search = MKLocalSearch(request: request)
        activeSearch = search
        searchTask = Task { [weak self] in
            do {
                let response = try await search.start()
                guard let self, generation == self.searchGeneration, !Task.isCancelled else { return }
                guard let item = response.mapItems.first else {
                    self.fail("Place not found", "That place could not be found.")
                    return
                }
                self.setDestination(item)
            } catch {
                guard let self, generation == self.searchGeneration, !Task.isCancelled else { return }
                self.fail("Search failed", "Check your connection and try again.")
            }
        }
    }

    /// Places matching what the driver said, nearest matches first as Apple
    /// ranks them.
    func places(matching words: String) async throws -> [MapDestination] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = words
        request.resultTypes = [.address, .pointOfInterest]
        if let here = currentCoordinate ?? DashboardModel.shared.sensors.coordinate {
            request.region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: here.latitude, longitude: here.longitude),
                span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)
            )
        }
        do {
            return try await MKLocalSearch(request: request).start().mapItems.map(Self.place)
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []
        }
    }

    private static func place(_ item: MKMapItem) -> MapDestination {
        let coordinate = item.placemark.coordinate
        return MapDestination(
            name: item.name ?? "Destination",
            address: item.placemark.title ?? "",
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
    }

    // MARK: Saved places

    private func save(_ completion: MKLocalSearchCompletion, as slot: SavedPlaces.Slot) {
        // The last address tapped wins, and cancelling drops it.
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            let request = MKLocalSearch.Request(completion: completion)
            let item = try? await MKLocalSearch(request: request).start().mapItems.first
            guard let self, !Task.isCancelled else { return }
            guard let item else {
                self.saveError = "Check your connection and try again."
                return
            }
            self.changeSaved { $0.set(Self.place(item), as: slot) }
            self.savingAs = nil
            self.searchQuery = ""
        }
    }

    func changeSaved(_ change: (inout SavedPlaces) -> Void) {
        change(&saved)
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: Self.savedKey)
        }
    }

    private static func loadSaved() -> SavedPlaces {
        UserDefaults.standard.data(forKey: savedKey)
            .flatMap { try? JSONDecoder().decode(SavedPlaces.self, from: $0) } ?? SavedPlaces()
    }

    // MARK: Routing

    private func fail(_ title: String, _ message: String) {
        isRouting = false
        routeErrorTitle = title
        routeError = message
    }

    private func setDestination(_ item: MKMapItem, as known: MapDestination? = nil, fromCar: Bool = false) {
        destinationItem = item
        destinationName = item.name
        let place = known ?? Self.place(item)
        // The last place's routes must not be offered for this one.
        routes = []
        selectedRouteID = nil
        routeRevision += 1
        destination = place
        startsWhenRouted = false
        recents = CarPlayMap.recents(recents, adding: place)
        calculateRoutes(fromCar: fromCar)
    }

    /// Route to a place chosen before, without searching again.
    func choose(recent place: MapDestination, fromCar: Bool = false) {
        // CarPlay can ask for a new place while the phone is guiding.
        if phase == .guiding || phase == .arrived { endGuidance() }
        showingSearch = false
        searchGeneration += 1
        searchTask?.cancel()
        activeSearch?.cancel()
        let coordinate = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = place.name
        setDestination(item, as: place, fromCar: fromCar)
    }

    /// Go, from the car's screen. Starts at once when the route is known,
    /// otherwise as soon as it is found. CarPlay offers no Start button
    /// afterwards, and the driver has already said where to go.
    func go(to place: MapDestination, routeID: Int? = nil) {
        // Already on the way there.
        if place == destination, phase == .guiding { return }
        if place == destination, phase != .arrived, !routes.isEmpty {
            selectedRouteID = routeID ?? selectedRouteID
            startGuidance()
        } else if place == destination, isRouting {
            // A second tap must not throw away the search and begin again.
            startsWhenRouted = true
        } else {
            choose(recent: place, fromCar: true)
            startsWhenRouted = true
        }
    }

    /// What the car's Turns tab shows. Nil when nothing is being guided.
    var carPlayGuidance: CarPlayGuidance? {
        if startsWhenRouted { return CarPlayGuidance(findingRouteTo: destinationName ?? "Destination") }
        guard phase == .guiding || phase == .arrived, let engine else { return nil }
        let arrival = Date.now.addingTimeInterval(engine.estimatedTimeRemaining).formatted(date: .omitted, time: .shortened)
        return CarPlayGuidance(
            engine: engine, isRerouting: isRerouting, destination: destinationName ?? "Destination",
            arrival: arrival, units: .region,
            readings: DashboardPreferences.shared.mapReadings.carTiles(CarPlayCopySource.tileInputs(), units: .region),
            outlook: isRerouting ? nil : CarPlayGuidance.remainingTrip(
                engine: engine, economy: economy, supply: supply, units: .region,
                costText: { DashboardPreferences.shared.costText($0, units: .region) }
            )
        )
    }

    func clearRecents() {
        recents = []
    }

    /// Apple Maps has taken over the directions, so stop ours: two voices
    /// would talk over each other.
    func handedOffToMaps() {
        // Nor may a route still being worked out start them later.
        startsWhenRouted = false
        if phase == .guiding { endGuidance() }
    }

    private func calculateRoutes(fromCar: Bool) {
        guard let destinationItem else { return }
        isRouting = true
        routeError = nil
        routingTask?.cancel()
        directions?.cancel()
        routingTask = Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await self.requestRoutes(to: destinationItem)
                if Task.isCancelled { return }
                let built = response.routes.enumerated().map { index, route in
                    MapRoute(id: index, route: route, plan: Self.plan(for: route))
                }
                guard !built.isEmpty else { throw MKError(.directionsNotFound) }
                // Hold the route overview: while following, the next GPS fix
                // would zoom straight back to the driver.
                self.followsUser = false
                self.routes = built
                self.selectedRouteID = built.first?.id
                self.routeRevision += 1
                self.isRouting = false
                if self.phase == .browsing { self.phase = .planning }
                if self.startsWhenRouted {
                    self.startsWhenRouted = false
                    self.startGuidance()
                }
            } catch {
                if Task.isCancelled { return }
                self.routes = []
                if let access = self.dashboard?.sensors.locationAccess, access != .allowed {
                    self.fail("Location needed", "Routes start from where you are. Allow location for this app, then try again.")
                } else {
                    self.fail("No route found", "No route could be calculated. Check your connection and try again.")
                }
                if self.phase == .planning { self.phase = .browsing }
                let notifyCar = fromCar || self.startsWhenRouted
                self.startsWhenRouted = false
                if notifyCar { self.carPlayRouteError.send(self.routeErrorTitle) }
            }
        }
    }

    private func requestRoutes(to destination: MKMapItem) async throws -> MKDirections.Response {
        let request = MKDirections.Request()
        request.source = MKMapItem.forCurrentLocation()
        request.destination = destination
        request.requestsAlternateRoutes = true
        request.transportType = .automobile
        let directions = MKDirections(request: request)
        self.directions = directions
        return try await directions.calculate()
    }

    /// Build the engine plan from an MKRoute: polyline coordinates, step
    /// instructions with their distances, and the expected travel time.
    static func plan(for route: MKRoute) -> NavRoutePlan {
        let polyline = route.polyline
        var coordinates = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: polyline.pointCount)
        polyline.getCoordinates(&coordinates, range: NSRange(location: 0, length: polyline.pointCount))
        let points = coordinates.map { NavCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
        let legs = route.steps.map { NavRouteStep(instructions: $0.instructions, distanceMeters: $0.distance) }
        return NavRoutePlan(points: points, mapKitLegs: legs, expectedTravelTime: route.expectedTravelTime)
    }

    // MARK: Efficiency

    /// What each route would cost in the car being driven.
    var routeInsights: [RouteEfficiency.Insight] { insights(for: routes) }

    private func insights(for routes: [MapRoute]) -> [RouteEfficiency.Insight] {
        RouteEfficiency.compare(
            routes.map { .init(id: $0.id, distanceMeters: $0.route.distance, travelTime: $0.plan.expectedTravelTime) },
            economy: economy,
            supply: supply
        )
    }

    private var economy: RouteEfficiency.Economy? { (dashboard ?? .shared).routeEconomy }

    private var supply: RouteEfficiency.Supply? {
        let dashboard = dashboard ?? .shared
        let isElectric = economy?.wattHoursPerMile != nil
        let percent = dashboard.liveReading(isElectric ? .displayedSocPercent : .fuelLevelPercent)
        let full = isElectric ? dashboard.effectivePlanning.inputs.usableKWh : dashboard.tankGallons
        guard let percent, let full else { return nil }
        return .init(percent: percent, fullAmount: full)
    }

    /// "Will I make it?" for what is left of the drive, or the chosen route.
    var tripCheck: TripCheck.Result? {
        if phase == .guiding {
            guard let engine, let economy, let supply else { return nil }
            return TripCheck.check(
                percent: supply.percent, fullAmount: supply.fullAmount, economy: economy,
                distanceMeters: engine.distanceRemainingMeters, travelTime: engine.estimatedTimeRemaining
            )
        }
        return routeInsights.first { $0.id == selectedRoute?.id }?.check
    }

    /// What is missing for an answer, when the driver can do something about it.
    var tripCheckHint: String? {
        guard let economy, supply == nil else { return nil }
        if economy.wattHoursPerMile != nil { return "Connect your adapter to see if you'll make it" }
        guard economy.milesPerGallon != nil else { return nil }
        return (dashboard ?? .shared).tankGallons == nil
            ? "Add your tank size to see if you'll make it"
            : "Connect an adapter that reads fuel level to see if you'll make it"
    }

    /// The answer and advice on separate lines, for CarPlay's opened card.
    private func note(_ check: TripCheck.Result?) -> String {
        [check?.text(units: .region), check?.advice(units: .region)].compactMap { $0 }.joined(separator: "\n")
    }

    var carPlayNote: String { note(tripCheck) }

    private static func viaPoints(for routes: [MapRoute]) -> [Int: NavCoordinate] {
        var points: [Int: NavCoordinate] = [:]
        for route in routes {
            points[route.id] = RouteEfficiency.viaPoint(
                of: route.plan.points,
                others: routes.filter { $0.id != route.id }.map(\.plan.points)
            )
        }
        return points
    }

    /// The routes as CarPlay offers them. Any whose roads can't be told apart
    /// is left out, since Apple Maps could not be asked to take it.
    var carPlayRoutes: [CarPlayMap.RouteChoice] {
        zip(routes, routeInsights).compactMap { route, insight in
            guard let pin = viaPoints[route.id] else { return nil }
            let arrival = Date.now.addingTimeInterval(route.plan.expectedTravelTime).formatted(date: .omitted, time: .shortened)
            return CarPlayMap.RouteChoice(
                name: route.summary,
                detail: CarPlayMap.RouteChoice.detail(use: insight.useText(units: .region), arrival: arrival),
                isFastest: insight.isFastest,
                isMostEfficient: insight.isMostEfficient,
                pin: pin,
                via: insight.isFastest ? nil : pin,
                note: [
                    DashboardPreferences.shared.costText(insight, units: .region).map { "Costs about \($0)" },
                    note(insight.check),
                ].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n"),
                routeID: route.id
            )
        }
    }

    // MARK: Selection and planning state

    var selectedRoute: MapRoute? {
        routes.first { $0.id == selectedRouteID } ?? routes.first
    }

    func select(_ route: MapRoute) {
        selectedRouteID = route.id
    }

    /// Lines for the surface: alternatives under the selected route.
    var routeLines: [MapRouteLine] {
        #if DEBUG
        if let fixtureRouteLines { return fixtureRouteLines }
        #endif
        return routes.map {
            MapRouteLine(
                id: $0.id,
                polyline: $0.route.polyline,
                isSelected: $0.id == selectedRoute?.id,
                revision: routeRevision
            )
        }
    }

    var destinationCoordinate: CLLocationCoordinate2D? {
        #if DEBUG
        if let fixtureDestination { return fixtureDestination }
        #endif
        return destinationItem?.placemark.coordinate
    }

    #if DEBUG
    /// Screenshot-fixture overrides (CI drive-screenshots job); never set
    /// outside `MapFixtureView`.
    var fixtureRouteLines: [MapRouteLine]?
    var fixtureDestination: CLLocationCoordinate2D?

    private final class FixtureRoute: MKRoute {
        private let title: String
        private let meters: Double
        private let seconds: TimeInterval
        init(title: String, meters: Double, seconds: TimeInterval) {
            self.title = title
            self.meters = meters
            self.seconds = seconds
        }
        override var name: String { title }
        override var distance: CLLocationDistance { meters }
        override var expectedTravelTime: TimeInterval { seconds }
    }

    /// Choosing between three routes, for checking the route list.
    static func planningFixture() -> DriveMapModel {
        let model = guidanceFixture()
        model.engine = nil
        let start = NavCoordinate(latitude: 28.0836, longitude: -80.6081)
        model.routes = [("I-95 N", 48_000.0, 1_620.0), ("US-1 N", 39_000, 2_280), ("FL-A1A", 43_000, 2_700)]
            .enumerated().map { index, route in
                MapRoute(id: index, route: FixtureRoute(title: route.0, meters: route.1, seconds: route.2), plan: NavRoutePlan(
                    points: [start, NavCoordinate(latitude: start.latitude + route.1 / 111_195, longitude: start.longitude)],
                    steps: [NavRouteStep(instructions: "Arrive at Melbourne Beach", distanceMeters: route.1)],
                    expectedTravelTime: route.2
                ))
            }
        model.selectedRouteID = 0
        model.phase = .planning
        return model
    }

    /// Mid-guidance on a synthetic route in Melbourne, FL, for the
    /// screenshot job: the plan is built directly (no MKDirections), the
    /// engine advanced partway down the first leg, voice muted.
    static func guidanceFixture() -> DriveMapModel {
        let model = DriveMapModel()
        let start = NavCoordinate(latitude: 28.0836, longitude: -80.6081)
        let corner = NavCoordinate(latitude: 28.0836, longitude: -80.5830)
        let end = NavCoordinate(latitude: 28.1045, longitude: -80.5830)
        let plan = NavRoutePlan(
            points: [start, corner, end],
            steps: [
                NavRouteStep(instructions: "Head east on Eau Gallie Blvd NE", distanceMeters: 2_430),
                NavRouteStep(instructions: "Turn left onto S Patrick Dr", distanceMeters: 2_340),
                NavRouteStep(instructions: "Arrive at Melbourne Beach", distanceMeters: 0),
            ],
            expectedTravelTime: 540
        )
        var coordinates = [start, corner, end].map {
            CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
        }
        model.fixtureRouteLines = [MapRouteLine(id: 0, polyline: MKPolyline(coordinates: &coordinates, count: coordinates.count), isSelected: true)]
        model.fixtureDestination = coordinates.last
        model.destinationName = "Melbourne Beach"
        if UserDefaults.standard.bool(forKey: "BeckifyDriveVoiceScript") {
            model.runVoiceScript(start: start)
            return model
        }
        if UserDefaults.standard.bool(forKey: "BeckifyCoDriverScript") {
            model.runCoDriverScript(start: start)
            return model
        }
        model.voiceEnabled = false
        var engine = NavigationEngine(route: plan)
        // About 900 m into the first leg: banner shows ~1,530 m to the turn.
        _ = engine.update(coordinate: NavCoordinate(latitude: 28.0836, longitude: -80.5988))
        model.engine = engine
        model.phase = .guiding
        model.followsUser = true
        return model
    }

    func runCarPlayDemo() {
        guard phase == .browsing else { return }
        // The route and its reserve must use the same sample car as the
        // gauges, even if this phone is paired to a real adapter.
        connect(to: MapFixtureView.carPlayDemo)
        destinationName = "Melbourne Beach"
        runVoiceScript(start: NavCoordinate(latitude: 28.0836, longitude: -80.6081))
    }

    /// A scripted drive for listening to guidance: departure, every announce
    /// band, one off-route event, the replacement route and arrival. Launch
    /// with `-BeckifyDriveVoiceScript YES`. The fixes are fed to the same
    /// `locationUpdated` the GPS uses.
    private func runVoiceScript(start: NavCoordinate) {
        let east = 1.0 / (111_320 * cos(start.latitude * .pi / 180))
        let north = 1.0 / 111_320
        func at(_ eastMeters: Double, _ northMeters: Double) -> NavCoordinate {
            NavCoordinate(latitude: start.latitude + northMeters * north, longitude: start.longitude + eastMeters * east)
        }
        func plan(_ points: [NavCoordinate], _ steps: [(String, Double)]) -> NavRoutePlan {
            NavRoutePlan(points: points, steps: steps.map { NavRouteStep(instructions: $0.0, distanceMeters: $0.1) },
                         expectedTravelTime: 540)
        }
        let first = plan([at(0, 0), at(1_500, 0), at(1_500, 3_000)], [
            ("Head east on Eau Gallie Blvd NE", 1_500),
            ("Turn left onto S Patrick Dr", 3_000),
            ("Arrive at Melbourne Beach", 0),
        ])
        let replacement = plan([at(1_700, 600), at(1_500, 600), at(1_500, 2_200), at(3_000, 2_200)], [
            ("Head west on Pinetree Dr", 200),
            ("Turn right onto S Patrick Dr", 1_600),
            ("Turn right onto Pineda Cswy", 1_500),
            ("The destination is on your right", 0),
        ])
        voiceEnabled = true
        Task { @MainActor [weak self] in
            @MainActor func pause(_ seconds: Double = 8) async { try? await Task.sleep(for: .seconds(seconds)) }
            @MainActor func drive(_ fixes: [NavCoordinate]) async {
                for fix in fixes {
                    self?.locationUpdated(DriveGeoPoint(latitude: fix.latitude, longitude: fix.longitude))
                    await pause()
                }
            }
            @MainActor func begin(_ route: NavRoutePlan) {
                self?.engine = NavigationEngine(route: route)
                self?.phase = .guiding
            }
            await pause(3)
            begin(first)
            self?.announceDeparture()
            await pause()
            // 1000, 400 and 150 m before the left turn, then the turn.
            await drive([at(520, 0), at(1_120, 0), at(1_365, 0), at(1_470, 0)])
            // Past the turn, then well off the line.
            await drive([at(1_500, 250), at(1_750, 500), at(1_800, 560), at(1_850, 600)])
            begin(replacement)
            await drive([at(1_690, 600), at(1_500, 640), at(1_500, 1_250), at(1_500, 1_850), at(1_500, 2_075), at(1_500, 2_175)])
            await drive([at(1_900, 2_200), at(2_500, 2_200), at(2_900, 2_200), at(2_990, 2_200)])
            NSLog("NavVoice script finished")
        }
    }

    /// A 27 km drive at 96 km/h with three turns, for listening to the small
    /// talk. Launch with `-BeckifyCoDriverScript YES -beckify.drive.coDriver
    /// plenty`. Quiet stretches are skipped, talking runs in real time.
    private func runCoDriverScript(start: NavCoordinate) {
        let east = 1.0 / (111_320 * cos(start.latitude * .pi / 180)), north = 1.0 / 111_320
        let corners: [(east: Double, north: Double)] = [(0, 0), (12_000, 0), (12_000, 8_000), (17_000, 8_000), (17_000, 10_000)]
        func at(_ point: (east: Double, north: Double)) -> NavCoordinate {
            NavCoordinate(latitude: start.latitude + point.north * north, longitude: start.longitude + point.east * east)
        }
        let plan = NavRoutePlan(points: corners.map(at), steps: [
            NavRouteStep(instructions: "Head east on Eau Gallie Blvd", distanceMeters: 12_000),
            NavRouteStep(instructions: "Turn left onto S Patrick Dr", distanceMeters: 8_000),
            NavRouteStep(instructions: "Turn right onto Pineda Cswy", distanceMeters: 5_000),
            NavRouteStep(instructions: "Turn left onto N Wickham Rd", distanceMeters: 2_000),
            NavRouteStep(instructions: "The destination is on your left", distanceMeters: 0),
        ], expectedTravelTime: 1_010)
        voiceEnabled = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self else { return }
            let began = Date()
            var elapsed = 0.0, along = 0.0
            CoDriverSession.scriptedNow = began
            coDriver = CoDriverSession(voice: voice)
            engine = NavigationEngine(route: plan)
            phase = .guiding
            announceDeparture()
            while phase == .guiding {
                let quiet = voice.isFree
                try? await Task.sleep(for: .seconds(quiet ? 0.02 : 1))
                elapsed += 1
                along += 96 / 3.6
                CoDriverSession.scriptedNow = began.addingTimeInterval(elapsed)
                var left = along, point = corners[0]
                for (from, to) in zip(corners, corners.dropFirst()) {
                    let length = abs(to.east - from.east) + abs(to.north - from.north), part = min(1, left / length)
                    point = (from.east + (to.east - from.east) * part, from.north + (to.north - from.north) * part)
                    left -= length
                    if left <= 0 { break }
                }
                let fix = at(point)
                locationUpdated(DriveGeoPoint(latitude: fix.latitude, longitude: fix.longitude))
            }
            NSLog("CoDriver script arrived after %.0f s", elapsed)
        }
    }
    #endif

    func cancelPlanning() {
        startsWhenRouted = false
        searchGeneration += 1
        searchTask?.cancel()
        activeSearch?.cancel()
        routingTask?.cancel()
        rerouteTask?.cancel()
        directions?.cancel()
        routes = []
        selectedRouteID = nil
        destinationItem = nil
        destinationName = nil
        destination = nil
        engine = nil
        guidedRoute = nil
        isRerouting = false
        isRouting = false
        routeRevision += 1
        followsUser = true
        voice.stop()
        phase = .browsing
    }
}

/// MKLocalSearchCompleter's delegate is NSObject-based; this shim forwards
/// results into the model.
private final class CompleterDelegate: NSObject, MKLocalSearchCompleterDelegate {
    private let onResults: ([MKLocalSearchCompletion]) -> Void

    init(onResults: @escaping ([MKLocalSearchCompletion]) -> Void) {
        self.onResults = onResults
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        onResults(completer.results)
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        onResults([])
    }
}
