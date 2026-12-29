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

    func testTheDistanceCountsDownThroughTheBandsOnTheTenSecondCadence() {
        var engine = engine()
        var clock = CarPlayGuidanceClock()
        var shown: [String] = []
        // One fix a second at about 27 mph, down to the turn.
        for second in 0..<88 {
            engine.update(coordinate: fix(before: 1_050 - Double(second) * 12))
            if let screen = clock.publish(screen(engine), now: noon.addingTimeInterval(Double(second))) { shown.append(screen.rows[0].title) }
        }
        // 450 m then 330 m is the 400 m band; 210 m then 90 m is the 150 m band.
        XCTAssertEqual(shown, ["0.7 mi", "0.6 mi", "0.5 mi", "0.4 mi", "0.4 mi", "1500 ft", "1100 ft", "700 ft", "300 ft"])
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

    func testLeavingTheRouteShowsAndThenTheNewRoute() {
        var engine = engine()
        var clock = CarPlayGuidanceClock()
        engine.update(coordinate: fix(before: 900))
        _ = clock.publish(screen(engine), now: noon)
        for _ in 0..<3 { engine.update(coordinate: NavCoordinate(latitude: 28.09, longitude: -80.59)) }
        let off = clock.publish(screen(engine), now: noon.addingTimeInterval(10))
        XCTAssertEqual(off?.rows[0].title, "Finding a new route")
        XCTAssertEqual(screen(self.engine(), rerouting: true).rows[0].title, "Finding a new route")
        XCTAssertNotNil(clock.publish(screen(self.engine()), now: noon.addingTimeInterval(20)))
    }

    func testAfterTheTurnTheRoadChangesAndArrivalIsShown() {
        var engine = engine()
        var clock = CarPlayGuidanceClock()
        engine.update(coordinate: fix(before: 20))
        _ = clock.publish(screen(engine), now: noon)
        engine.update(coordinate: NavCoordinate(latitude: 28.09, longitude: -80.5830))
        let turned = clock.publish(screen(engine), now: noon.addingTimeInterval(10))
        XCTAssertEqual(turned?.rows[0].detail, "Arrive at the destination")
        XCTAssertTrue(turned?.rows.contains { $0.title == "On S Patrick Dr" } ?? false)
        engine.update(coordinate: end)
        let arrived = clock.publish(screen(engine), now: noon.addingTimeInterval(20))
        XCTAssertEqual(arrived?.rows.map(\.title), ["You've arrived"])
        XCTAssertEqual(arrived?.rows[0].detail, "Beach House")
        XCTAssertTrue(arrived?.hasArrived ?? false)
    }

    func testLimitedDisplaysKeepTheNextInstructionAndAnExit() {
        var engine = engine()
        engine.update(coordinate: fix(before: 900))
        let gauges = MapReadings().carTiles(.init(layout: .ev, socPercent: 72), units: units)
        let active = CarPlayGuidance(engine: engine, isRerouting: false, destination: "Beach House",
                                     arrival: "3:40 PM", units: units, readings: gauges,
                                     outlook: .init("Est. 70% on arrival", symbol: "bolt.fill"))
        let finding = CarPlayGuidance(findingRouteTo: "Beach House")
        engine.update(coordinate: end)
        let arrived = screen(engine)
        for (state, exit) in [(active, CarPlayGuidance.Item.end), (finding, .cancel), (arrived, .done)] {
            XCTAssertTrue(state.items(limit: 0, canOpenMaps: true).isEmpty)
            for limit in 1...12 {
                let items = state.items(limit: limit, canOpenMaps: true)
                XCTAssertLessThanOrEqual(items.count, limit)
                XCTAssertEqual(items.filter { $0 == exit }.count, 1)
                if limit > 1 { XCTAssertEqual(items.first, .information(state.rows[0])) }
            }
        }
        let full = active.items(limit: 12, canOpenMaps: true)
        XCTAssertEqual(full[1], .gauges)
        XCTAssertEqual(full[2], .information(active.outlook!))
        XCTAssertTrue(full.contains(.voice))
        XCTAssertEqual(full.last, .appleMaps)
        XCTAssertFalse(active.items(limit: 12, canOpenMaps: false).contains(.appleMaps))
        XCTAssertEqual(arrived.items(limit: 12, canOpenMaps: true), [.information(arrived.rows[0]), .done])
    }

    func testRemainingEnergyUsesOnlyTheUntraveledLegAndRequiresALevelForReserve() throws {
        var engine = engine()
        let economy = RouteEfficiency.Economy(shape: .electric, wattHoursPerMile: 300)
        func estimate(_ level: Double?) -> CarPlayGuidance.Row? {
            CarPlayGuidance.remainingTrip(engine: engine, economy: economy,
                supply: level.map { .init(percent: $0, fullAmount: 60) }, units: units, costText: { _ in "$0.20" })
        }
        let start = try XCTUnwrap(estimate(nil))
        XCTAssertEqual(start.title, "Energy to destination")
        XCTAssertTrue(start.detail.hasSuffix("kWh est. · $0.20"))
        engine.update(coordinate: fix(before: 100))
        XCTAssertNotEqual(estimate(nil)?.detail, start.detail)
        XCTAssertTrue(try XCTUnwrap(estimate(80)).title.contains("% on arrival"))
        XCTAssertTrue(try XCTUnwrap(estimate(10)).title.hasPrefix("Tight"))
        XCTAssertEqual(estimate(0)?.title, "Charge may fall short")
        XCTAssertEqual(estimate(101)?.title, start.title)
        engine.update(coordinate: end)
        XCTAssertNil(estimate(80))
    }

    func testRemainingFuelUsesRegionalUnitsAndDisappearsDuringRerouting() throws {
        let engine = engine()
        func fuel(_ units: DriveUnitPreference) -> CarPlayGuidance.Row? {
            CarPlayGuidance.remainingTrip(engine: engine, economy: .init(shape: .engine, milesPerGallon: 30),
                supply: .init(percent: 80, fullAmount: 12), units: units, costText: { _ in nil })
        }
        let metric = try XCTUnwrap(fuel(.init(speed: .kmh, temperature: .celsius)))
        XCTAssertTrue(metric.title.contains(" L on arrival"))
        XCTAssertTrue(metric.detail.hasSuffix(" L est."))
        XCTAssertTrue(try XCTUnwrap(fuel(units)).title.contains(" gal on arrival"))
        XCTAssertNil(CarPlayGuidance.remainingTrip(engine: engine, economy: .init(shape: .engine),
                                                   supply: nil, units: units, costText: { _ in nil }))
        let rerouting = CarPlayGuidance(engine: engine, isRerouting: true, destination: "Home",
                                        arrival: "3 PM", units: units, outlook: metric)
        XCTAssertNil(rerouting.outlook)
    }

    func testPreparationSkipsIntermediateFixesButIsImmediateForGoAndItsActualResult() {
        var clock = CarPlayGuidanceClock()
        let active = screen(engine())
        XCTAssertNotNil(clock.publish(active, now: noon))
        for second in 1..<10 {
            XCTAssertFalse(clock.shouldPrepare(findingRoute: false, now: noon.addingTimeInterval(Double(second))))
        }
        XCTAssertTrue(clock.shouldPrepare(findingRoute: false, now: noon.addingTimeInterval(10)))
        XCTAssertTrue(clock.shouldPrepare(findingRoute: false, now: noon.addingTimeInterval(-1)))
        XCTAssertNotNil(clock.publish(.init(findingRouteTo: "Beach House"), now: noon.addingTimeInterval(2)))
        XCTAssertTrue(clock.shouldPrepare(findingRoute: false, now: noon.addingTimeInterval(3)))
        XCTAssertNotNil(clock.publish(active, now: noon.addingTimeInterval(3)))
        XCTAssertFalse(clock.shouldPrepare(findingRoute: false, now: noon.addingTimeInterval(12)))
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
        let pins = CarPlayMap.pins(current: place, recents: [], routes: routes, isGuiding: false, car: nil)
        XCTAssertEqual(pins.map(\.routeID), [2, 0])
    }
}

/// The driver's readings beside the directions.
final class CarPlayGuidanceReadingsTests: XCTestCase {
    private let us = DriveUnitPreference(speed: .mph, temperature: .fahrenheit)
    private let bolt = DriveCarPlayTileInputs(layout: .ev, socPercent: 72, powerKW: 18, speedKph: 72.4, speedSource: "OBD", rangeMiles: 171)

    func testSpeedComesFirstThenTheDriversPicksInOrder() {
        let tiles = MapReadings(saved: "range,charge").carTiles(bolt, units: us)
        XCTAssertEqual(tiles.map(\.kind), [.speed, .range, .charge])
    }

    func testNothingPickedShowsAFewLiveOnes() {
        let tiles = MapReadings().carTiles(bolt, units: us)
        XCTAssertEqual(tiles.first?.kind, .speed)
        XCTAssertEqual(tiles.count, 4)
        XCTAssertEqual(Set(tiles.map(\.kind)).count, 4)
        XCTAssertTrue(tiles.contains { $0.kind == .charge }, "\(tiles.map(\.kind))")
    }

    func testAReadingIsItsValueWithItsNameBelow() {
        let reading = CarPlayGuidance.Reading(MapReadings(saved: "charge").carTiles(bolt, units: us)[1])
        XCTAssertEqual(reading.value, "72%")
        XCTAssertEqual(reading.kind, .charge)
        XCTAssertFalse(reading.name.isEmpty)
        let speed = CarPlayGuidance.Reading(MapReadings().carTiles(bolt, units: us)[0])
        XCTAssertEqual(speed.value, "45 mph")
    }

    func testAMissingReadingIsADashWithoutAUnit() {
        let tile = MapReadings(saved: "packTemp").carTiles(DriveCarPlayTileInputs(layout: .ev), units: us)[1]
        XCTAssertEqual(CarPlayGuidance.Reading(tile).value, DriveCarPlayTiles.missing)
    }

    func testNewReadingsAloneRefreshTheScreenOnTheSameCadence() {
        let line = [NavCoordinate(latitude: 28, longitude: -80), NavCoordinate(latitude: 28.1, longitude: -80)]
        let engine = NavigationEngine(route: NavRoutePlan(points: line, steps: [NavRouteStep(instructions: "Head north on A1A", distanceMeters: 11_000)], expectedTravelTime: 600))
        func screen(_ charge: Double) -> CarPlayGuidance {
            var input = bolt
            input.socPercent = charge
            return CarPlayGuidance(engine: engine, isRerouting: false, destination: "Home", arrival: "3:40 PM", units: us,
                                   readings: MapReadings(saved: "charge").carTiles(input, units: us))
        }
        var clock = CarPlayGuidanceClock()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNotNil(clock.publish(screen(72), now: start))
        XCTAssertNil(clock.publish(screen(71), now: start.addingTimeInterval(9)))
        XCTAssertEqual(clock.publish(screen(71), now: start.addingTimeInterval(10))?.readings.last?.value, "71%")
    }

    func testAnEstimateSaysSo() {
        var tile = MapReadings(saved: "range").carTiles(bolt, units: us)[1]
        tile.isEstimate = true
        XCTAssertEqual(CarPlayGuidance.Reading(tile).name, "Est. " + tile.title)
        tile.isEstimate = false
        XCTAssertEqual(CarPlayGuidance.Reading(tile).name, tile.title)
    }

    /// An arrival held back by the cadence must show the moment it may, not
    /// at the gauges' next refresh.
    func testTheClockSaysWhenAHeldBackScreenMayShow() {
        let line = [NavCoordinate(latitude: 28, longitude: -80), NavCoordinate(latitude: 28.1, longitude: -80)]
        let engine = NavigationEngine(route: NavRoutePlan(points: line, steps: [NavRouteStep(instructions: "Head north on A1A", distanceMeters: 11_000)], expectedTravelTime: 600))
        let screen = CarPlayGuidance(engine: engine, isRerouting: false, destination: "Home", arrival: "3:40 PM", units: us)
        var clock = CarPlayGuidanceClock()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(clock.nextCheck(now: start))
        _ = clock.publish(screen, now: start)
        XCTAssertEqual(clock.nextCheck(now: start.addingTimeInterval(1)), start.addingTimeInterval(10))
        XCTAssertNil(clock.nextCheck(now: start.addingTimeInterval(10)))
    }

    // MARK: While the route is found

    /// Go has to answer at once: finding a route can take seconds.
    func testGoShowsThatTheRouteIsBeingFound() {
        let screen = CarPlayGuidance(findingRouteTo: "Publix")
        XCTAssertEqual(screen.rows.map(\.title), ["Finding your route"])
        XCTAssertEqual(screen.rows.map(\.detail), ["Publix"])
        XCTAssertFalse(screen.hasArrived)
        XCTAssertTrue(screen.isFindingRoute)
    }

    /// The driver's own tap is not a periodic refresh, so the first turn does
    /// not wait ten seconds behind "Finding your route".
    func testTheFirstTurnReplacesFindingARouteAtOnce() {
        var clock = CarPlayGuidanceClock()
        let start = Date(timeIntervalSince1970: 1_000)
        XCTAssertNotNil(clock.publish(CarPlayGuidance(findingRouteTo: "Publix"), now: start))
        let turn = CarPlayGuidance(findingRouteTo: "Home")
        XCTAssertNotNil(clock.publish(turn, now: start.addingTimeInterval(1)))
    }
}
