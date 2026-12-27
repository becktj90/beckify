import XCTest
@testable import BeckifyMath

/// Guidance from GPS fix to the car's screen: a seeded route, simulated fixes,
/// and what the CarPlay Directions tab shows for each.
final class CarPlayGuidanceTests: XCTestCase {
    private let start = NavCoordinate(latitude: 28.0836, longitude: -80.6081)
    private let corner = NavCoordinate(latitude: 28.0836, longitude: -80.5830)
    private let end = NavCoordinate(latitude: 28.1045, longitude: -80.5830)
    private let units = DriveUnitPreference(speed: .mph, temperature: .fahrenheit)
    private let noon = Date(timeIntervalSince1970: 1_800_000_000)

    private func engine() -> NavigationEngine {
        let first = NavGeometry.distanceMeters(from: start, to: corner), second = NavGeometry.distanceMeters(from: corner, to: end)
        return NavigationEngine(route: NavRoutePlan(points: [start, corner, end], steps: [
            NavRouteStep(instructions: "Head east on Eau Gallie Blvd", distanceMeters: first),
            NavRouteStep(instructions: "Turn left onto S Patrick Dr", distanceMeters: second),
            NavRouteStep(instructions: "Arrive at the destination", distanceMeters: 0),
        ], expectedTravelTime: 540))
    }

    /// A fix this far before the turn.
    private func fix(before meters: Double) -> NavCoordinate {
        let perDegree = 111_194.9 * cos(28.0836 * .pi / 180)
        return NavCoordinate(latitude: 28.0836, longitude: corner.longitude - meters / perDegree)
    }

    private func screen(_ engine: NavigationEngine, rerouting: Bool = false) -> CarPlayGuidance {
        CarPlayGuidance(engine: engine, isRerouting: rerouting, destination: "Beach House", arrival: "3:40 PM", units: units)
    }

    func testTheNextTurnItsDistanceAndTheRoadAreShown() {
        var engine = engine()
        engine.update(coordinate: fix(before: 900))
        let shown = screen(engine)
        XCTAssertEqual(shown.rows[0].title, "0.6 mi")
        XCTAssertEqual(shown.rows[0].detail, "Turn left onto S Patrick Dr")
        XCTAssertEqual(shown.rows[0].symbol, "arrow.turn.up.left")
        XCTAssertEqual(shown.rows[1].title, "Then arrive")
        XCTAssertEqual(shown.rows[2].title, "On Eau Gallie Blvd")
        XCTAssertTrue(shown.rows[3].title.hasSuffix("mi, arrive 3:40 PM"), shown.rows[3].title)
        XCTAssertEqual(shown.rows[3].detail, "Beach House")
    }

    func testTheDistanceCountsDownThroughTheBandsAndEachShowsAtOnce() {
        var engine = engine()
        var clock = CarPlayGuidanceClock()
        var shown: [String] = []
        // One fix a second at about 50 mph: far faster than the 10 s floor.
        for second in 0..<48 {
            engine.update(coordinate: fix(before: 1_050 - Double(second) * 22))
            if let screen = clock.publish(screen(engine), now: noon.addingTimeInterval(Double(second))) { shown.append(screen.rows[0].title) }
        }
        // The bands, "Now", and nothing more often than ten seconds between.
        XCTAssertEqual(shown.first, "0.7 mi")
        XCTAssertTrue(shown.contains("1300 ft"), "\(shown)") // crossing 400 m
        XCTAssertTrue(shown.contains("500 ft"), "\(shown)") // crossing 150 m
        XCTAssertTrue(shown.contains("Now"), "\(shown)")
        XCTAssertLessThanOrEqual(shown.count, 10, "\(shown)")
    }

    func testRoutineCountdownWaitsTenSeconds() {
        var engine = engine()
        var clock = CarPlayGuidanceClock()
        engine.update(coordinate: fix(before: 2_000))
        XCTAssertNotNil(clock.publish(screen(engine), now: noon))
        XCTAssertNil(clock.publish(screen(engine), now: noon.addingTimeInterval(20)), "nothing changed")
        engine.update(coordinate: fix(before: 1_700))
        XCTAssertNotNil(clock.publish(screen(engine), now: noon.addingTimeInterval(20)))
        engine.update(coordinate: fix(before: 1_400))
        XCTAssertNil(clock.publish(screen(engine), now: noon.addingTimeInterval(29)))
        XCTAssertNotNil(clock.publish(screen(engine), now: noon.addingTimeInterval(30)))
    }

    func testLeavingTheRouteShowsAtOnceAndThenTheNewRoute() {
        var engine = engine()
        var clock = CarPlayGuidanceClock()
        engine.update(coordinate: fix(before: 900))
        _ = clock.publish(screen(engine), now: noon)
        for _ in 0..<3 { engine.update(coordinate: NavCoordinate(latitude: 28.09, longitude: -80.59)) }
        let off = clock.publish(screen(engine), now: noon.addingTimeInterval(3))
        XCTAssertEqual(off?.rows[0].title, "Finding a new route")
        XCTAssertEqual(screen(self.engine(), rerouting: true).rows[0].title, "Finding a new route")
        XCTAssertNotNil(clock.publish(screen(self.engine()), now: noon.addingTimeInterval(4)))
    }

    func testAfterTheTurnTheRoadChangesAndArrivalIsShown() {
        var engine = engine()
        var clock = CarPlayGuidanceClock()
        engine.update(coordinate: fix(before: 20))
        _ = clock.publish(screen(engine), now: noon)
        engine.update(coordinate: NavCoordinate(latitude: 28.09, longitude: -80.5830))
        let turned = clock.publish(screen(engine), now: noon.addingTimeInterval(2))
        XCTAssertEqual(turned?.rows[0].detail, "Arrive at the destination")
        XCTAssertTrue(turned?.rows.contains { $0.title == "On S Patrick Dr" } ?? false)
        engine.update(coordinate: end)
        let arrived = clock.publish(screen(engine), now: noon.addingTimeInterval(3))
        XCTAssertEqual(arrived?.rows.map(\.title), ["You've arrived"])
        XCTAssertEqual(arrived?.rows[0].detail, "Beach House")
        XCTAssertTrue(arrived?.hasArrived ?? false)
    }

    func testRoadNames() {
        XCTAssertEqual(CarPlayGuidance.road(in: "Turn left onto S Patrick Dr"), "S Patrick Dr")
        XCTAssertEqual(CarPlayGuidance.road(in: "Take exit 42B onto I-95 N toward Jacksonville"), "I-95 N")
        XCTAssertEqual(CarPlayGuidance.road(in: "Head east on Alafaya Trl"), "Alafaya Trl")
        XCTAssertNil(CarPlayGuidance.road(in: "Turn left"))
        XCTAssertNil(CarPlayGuidance.road(in: ""))
    }

    func testMetric() {
        let metric = DriveUnitPreference(speed: .kmh, temperature: .celsius)
        XCTAssertEqual(CarPlayGuidance.distance(1_540, units: metric), "1.5 km")
        XCTAssertEqual(CarPlayGuidance.distance(410, units: metric), "400 m")
        XCTAssertEqual(CarPlayGuidance.distance(20, units: metric), "Now")
        XCTAssertEqual(CarPlayGuidance.distance(60, units: units), "200 ft")
    }

    // MARK: Starting from the car

    func testAPinKnowsWhichRouteItStarts() {
        let place = MapDestination(name: "Home", address: "", latitude: 28.1, longitude: -80.6)
        let via = NavCoordinate(latitude: 28.2, longitude: -80.5)
        let routes = [
            CarPlayMap.RouteChoice(name: "US-1", detail: "", isFastest: true, isMostEfficient: false, pin: via, via: nil, routeID: 0),
            CarPlayMap.RouteChoice(name: "A1A", detail: "", isFastest: false, isMostEfficient: true, pin: via, via: via, routeID: 2),
        ]
        let pins = CarPlayMap.pins(current: place, recents: [], routes: routes, progress: nil, car: nil)
        XCTAssertEqual(pins.map(\.routeID), [2, 0])
    }
}
