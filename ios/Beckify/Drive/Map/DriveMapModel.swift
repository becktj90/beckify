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
    @Published private(set) var routes: [MapRoute] = []
    @Published private(set) var selectedRouteID: Int?
    @Published private(set) var destinationName: String?
    @Published private(set) var isRouting = false
    @Published var routeError: String?
    private(set) var routeErrorTitle = "No route found"
    private var destinationItem: MKMapItem?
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
    /// The route actually being guided (a re-route replaces it).
    private var guidedRoute: MapRoute?
    private var rerouteTask: Task<Void, Never>?
    private var rerouteRetryAt: Date?
    private let voice = VoiceGuidance()

    /// Display units, mirrored from the dashboard preferences by the view
    /// so spoken distances match the banner.
    var units: DriveUnitPreference = DriveUnitPreference(speed: .mph, temperature: .fahrenheit)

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
    }

    // MARK: Guidance

    func startGuidance() {
        guard let route = selectedRoute else { return }
        guidedRoute = route
        engine = NavigationEngine(route: route.plan)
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
            speak("Re-routing", priority: .urgent, as: .offRoute)
            startReroute()
        case .arrived:
            speak(destinationName.map { "You've arrived at \($0)." } ?? "You've arrived.", priority: .notice,
                  as: .arrival(instruction: plan.steps.last?.instructions))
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
                guard let first = built.first else {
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
        guard voiceEnabled else { return }
        voice.speak(text, priority: priority, as: announcement)
    }

    // MARK: Search

    /// Resolve a tapped completion to a place, then route to it.
    func choose(completion: MKLocalSearchCompletion) {
        showingSearch = false
        searchGeneration += 1
        let generation = searchGeneration
        searchTask?.cancel()
        activeSearch?.cancel()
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

    // MARK: Routing

    private func fail(_ title: String, _ message: String) {
        isRouting = false
        routeErrorTitle = title
        routeError = message
    }

    private func setDestination(_ item: MKMapItem) {
        destinationItem = item
        destinationName = item.name
        calculateRoutes()
    }

    func calculateRoutes() {
        guard let destinationItem else { return }
        isRouting = true
        routeError = nil
        routingTask?.cancel()
        routingTask = Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await self.requestRoutes(to: destinationItem)
                if Task.isCancelled { return }
                let built = response.routes.enumerated().map { index, route in
                    MapRoute(id: index, route: route, plan: Self.plan(for: route))
                }
                // Hold the route overview: while following, the next GPS fix
                // would zoom straight back to the driver.
                self.followsUser = false
                self.routes = built
                self.selectedRouteID = built.first?.id
                self.routeRevision += 1
                self.isRouting = false
                if self.phase == .browsing { self.phase = .planning }
            } catch {
                if Task.isCancelled { return }
                self.routes = []
                if let access = self.dashboard?.sensors.locationAccess, access != .allowed {
                    self.fail("Location needed", "Routes start from where you are. Allow location for this app, then try again.")
                } else {
                    self.fail("No route found", "No route could be calculated. Check your connection and try again.")
                }
                if self.phase == .planning { self.phase = .browsing }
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
        model.voiceEnabled = false
        var engine = NavigationEngine(route: plan)
        // About 900 m into the first leg: banner shows ~1,530 m to the turn.
        _ = engine.update(coordinate: NavCoordinate(latitude: 28.0836, longitude: -80.5988))
        model.engine = engine
        model.phase = .guiding
        model.followsUser = true
        return model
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
    #endif

    func cancelPlanning() {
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
