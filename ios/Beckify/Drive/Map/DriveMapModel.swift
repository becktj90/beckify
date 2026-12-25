import BeckifyMath
import Foundation
import MapKit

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

    @Published private(set) var phase: Phase = .browsing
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
    private var destinationItem: MKMapItem?
    private var currentCoordinate: DriveGeoPoint?
    /// Bumped on every successful route calculation so the map redraws even
    /// when the new alternatives reuse the same IDs and selection.
    @Published private(set) var routeRevision = 0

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

    // MARK: Inputs from the view

    /// Every GPS fix the sensor store publishes lands here (about 1 Hz
    /// while driving). Guidance consumes it in the guidance layer; routing
    /// uses it to bias search and as the directions source.
    func locationUpdated(_ coordinate: DriveGeoPoint) {
        currentCoordinate = coordinate
        completer.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude),
            span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)
        )
    }

    // MARK: Search

    /// Resolve a tapped completion to a place, then route to it.
    func choose(completion: MKLocalSearchCompletion) {
        showingSearch = false
        searchGeneration += 1
        let generation = searchGeneration
        searchTask?.cancel()
        activeSearch?.cancel()
        let request = MKLocalSearch.Request(completion: completion)
        let search = MKLocalSearch(request: request)
        activeSearch = search
        searchTask = Task { [weak self] in
            do {
                let response = try await search.start()
                guard let self, generation == self.searchGeneration, !Task.isCancelled else { return }
                guard let item = response.mapItems.first else {
                    self.routeError = "That place could not be found."
                    return
                }
                self.setDestination(item)
            } catch {
                guard let self, generation == self.searchGeneration, !Task.isCancelled else { return }
                self.routeError = "Search failed. Check your connection and try again."
            }
        }
    }

    // MARK: Routing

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
                self.routes = built
                self.selectedRouteID = built.first?.id
                self.routeRevision += 1
                self.isRouting = false
                if self.phase == .browsing { self.phase = .planning }
            } catch {
                if Task.isCancelled { return }
                self.isRouting = false
                self.routes = []
                self.routeError = "No route could be calculated. Check your connection and try again."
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
        let steps = route.steps.map { NavRouteStep(instructions: $0.instructions, distanceMeters: $0.distance) }
        return NavRoutePlan(points: points, steps: steps, expectedTravelTime: route.expectedTravelTime)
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
        routes.map {
            MapRouteLine(
                id: $0.id,
                polyline: $0.route.polyline,
                isSelected: $0.id == selectedRoute?.id,
                revision: routeRevision
            )
        }
    }

    var destinationCoordinate: CLLocationCoordinate2D? {
        destinationItem?.placemark.coordinate
    }

    func cancelPlanning() {
        searchGeneration += 1
        searchTask?.cancel()
        activeSearch?.cancel()
        routingTask?.cancel()
        directions?.cancel()
        routes = []
        selectedRouteID = nil
        destinationItem = nil
        destinationName = nil
        isRouting = false
        routeRevision += 1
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
