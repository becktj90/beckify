import XCTest
@testable import BeckifyMath

final class RouteEfficiencyTests: XCTestCase {
    private typealias E = RouteEfficiency
    private let electric = E.Economy(shape: .electric, wattHoursPerMile: 250)
    private let gas = E.Economy(shape: .engine, milesPerGallon: 26)
    private func route(_ id: Int, miles: Double, minutes: Double) -> E.Route {
        E.Route(id: id, distanceMeters: miles * 1_609.344, travelTime: minutes * 60)
    }

    // MARK: Curves against EPA test cycles

    func testCurvesMatchTheCyclesTheyWereFittedTo() {
        // City (31.5 km/h average), highway (78) and fast freeway (110).
        XCTAssertEqual(E.relativeUse(.engine, averageKph: 31.5), 1.20, accuracy: 0.01)
        XCTAssertEqual(E.relativeUse(.engine, averageKph: 78), 0.85, accuracy: 0.01)
        XCTAssertEqual(E.relativeUse(.engine, averageKph: 110), 1.00, accuracy: 0.01)
        XCTAssertEqual(E.relativeUse(.electric, averageKph: 31.5), 0.93, accuracy: 0.01)
        XCTAssertEqual(E.relativeUse(.electric, averageKph: 78), 1.02, accuracy: 0.01)
        XCTAssertEqual(E.relativeUse(.electric, averageKph: 110), 1.25, accuracy: 0.01)
    }

    func testACrawlDoesNotBlowUp() {
        XCTAssertTrue(E.relativeUse(.engine, averageKph: 0).isFinite)
        XCTAssertEqual(E.relativeUse(.engine, averageKph: 0), E.relativeUse(.engine, averageKph: 10))
    }

    // MARK: Ranking

    func testAnElectricCarSavesOnTheSlowerShorterRoad() {
        let result = E.compare([route(0, miles: 22, minutes: 20), route(1, miles: 18, minutes: 27)], economy: electric, supply: nil)
        XCTAssertEqual(result.map(\.isFastest), [true, false])
        XCTAssertEqual(result.map(\.isMostEfficient), [false, true])
    }

    func testAGasCarPrefersTheFlowingHighwayOverStopAndGo() {
        let result = E.compare([route(0, miles: 11, minutes: 13), route(1, miles: 10, minutes: 32)], economy: gas, supply: nil)
        XCTAssertTrue(result[0].isMostEfficient)
        XCTAssertFalse(result[1].isMostEfficient)
    }

    func testANearTieGoesToTheFasterRoute() {
        let result = E.compare([route(0, miles: 10, minutes: 12.1), route(1, miles: 10, minutes: 12)], economy: electric, supply: nil)
        XCTAssertEqual(result.map(\.isMostEfficient), [false, true])
        XCTAssertEqual(result.map(\.isFastest), [false, true])
    }

    func testTheLabelNeverContradictsTheAmountsShown() {
        // Melbourne to Orlando airport in a Bolt EUV, as MapKit gave it.
        let car = E.Economy(shape: .electric, wattHoursPerMile: 263)
        let result = E.compare([route(0, miles: 62.7, minutes: 69), route(1, miles: 63.2, minutes: 72), route(2, miles: 65.4, minutes: 81)],
                               economy: car, supply: nil)
        let shown = result.compactMap { $0.useText(units: .systemDefault(measurementSystem: "us")) }
        XCTAssertEqual(result.first(where: \.isMostEfficient)?.useText(units: .systemDefault(measurementSystem: "us")), shown.min())
        XCTAssertNotEqual(shown[0], shown.min())
    }

    func testOneRouteHasNothingToCompare() {
        let only = E.compare([route(0, miles: 10, minutes: 12)], economy: electric, supply: nil)[0]
        XCTAssertFalse(only.isMostEfficient)
        XCTAssertFalse(only.isFastest)
        XCTAssertNotNil(only.amount)
    }

    // MARK: Amounts

    func testAmountsUseTheCarsOwnFigures() {
        let ev = E.compare([route(0, miles: 20, minutes: 20 / 48.467 * 60)], economy: electric, supply: nil)[0]
        XCTAssertEqual(ev.amount ?? 0, 20 * 0.25 * 1.02, accuracy: 0.05)
        XCTAssertEqual(ev.useText(units: .systemDefault(measurementSystem: "us")), String(format: "%.1f kWh est.", ev.amount ?? 0))
        let car = E.compare([route(0, miles: 26, minutes: 26 / 48.467 * 60)], economy: gas, supply: nil)[0]
        XCTAssertEqual(car.amount ?? 0, 0.85, accuracy: 0.02)
        XCTAssertTrue(car.useText(units: .systemDefault(measurementSystem: "us"))?.hasSuffix("gal est.") ?? false)
    }

    func testAnUnknownCarIsRankedWithoutInventedAmounts() {
        let result = E.compare([route(0, miles: 22, minutes: 20), route(1, miles: 18, minutes: 27)],
                               economy: E.Economy(shape: .electric), supply: nil)
        XCTAssertTrue(result[1].isMostEfficient)
        XCTAssertNil(result[1].amount)
        XCTAssertNil(result[1].useText(units: .systemDefault(measurementSystem: "us")))
    }

    func testTheAnswerAgreesWithTheAmountShown() throws {
        let supply = E.Supply(percent: 80, fullAmount: 65)
        let trip = E.compare([route(0, miles: 20, minutes: 25)], economy: electric, supply: supply)[0]
        XCTAssertEqual(try XCTUnwrap(trip.check).neededAmount, try XCTUnwrap(trip.amount), accuracy: 0.001)
        XCTAssertEqual(trip.check?.answer, .yes)
        let truck = E.compare([route(0, miles: 400, minutes: 400)], economy: gas, supply: E.Supply(percent: 50, fullAmount: 20))[0]
        XCTAssertEqual(try XCTUnwrap(truck.check).neededAmount, try XCTUnwrap(truck.amount), accuracy: 0.001)
        XCTAssertEqual(truck.check?.answer, .no)
        XCTAssertNil(E.compare([route(0, miles: 20, minutes: 25)], economy: electric, supply: nil)[0].check)
    }

    // MARK: Which figures apply

    func testEconomyFollowsTheChosenVehicle() {
        XCTAssertEqual(E.economy(for: .catalog(id: "ram-1500"), wattHoursPerMile: nil, layout: .powertrain).shape, .engine)
        XCTAssertNotNil(E.economy(for: .catalog(id: "ram-1500"), wattHoursPerMile: nil, layout: .powertrain).milesPerGallon)
        XCTAssertEqual(E.economy(for: .catalog(id: "chevrolet-bolt-ev"), wattHoursPerMile: 251, layout: .ev), E.Economy(shape: .electric, wattHoursPerMile: 251))
        XCTAssertEqual(E.economy(for: nil, wattHoursPerMile: nil, layout: .powertrain), E.Economy(shape: .engine))
        XCTAssertEqual(E.economy(for: nil, wattHoursPerMile: 263, layout: .ev), E.Economy(shape: .electric, wattHoursPerMile: 263))
    }

    func testAPlugInHybridGetsNoAmountBecauseItMayUseEither() {
        let phev = VehicleCatalog.vehicles(for: .plugInHybrid)[0]
        XCTAssertEqual(E.economy(for: .catalog(id: phev.id), wattHoursPerMile: 300, layout: .powertrain), E.Economy(shape: .electric))
    }

    // MARK: Sending the chosen route to Apple Maps

    func testTheViaPointIsWhereTheRouteDiffersMost() {
        let straight = (0...10).map { NavCoordinate(latitude: 28, longitude: -80 + Double($0) * 0.01) }
        let bulge: [Double] = [0, 0.012, 0.014, 0.016, 0.018, 0.020, 0.018, 0.016, 0.014, 0.012, 0]
        let detour = zip(straight, bulge).map { NavCoordinate(latitude: 28 + $1, longitude: $0.longitude) }
        let via = E.viaPoint(of: detour, others: [straight])
        XCTAssertEqual(via?.latitude ?? 0, 28.02, accuracy: 0.0001)
        XCTAssertNil(E.viaPoint(of: straight, others: [straight]))
        XCTAssertNil(E.viaPoint(of: straight, others: []))
    }

    func testTheMapsLinkCarriesTheViaPoint() {
        let place = MapDestination(name: "A", address: "", latitude: 28.1045, longitude: -80.583)
        XCTAssertEqual(place.directionsURL(via: NavCoordinate(latitude: 28.05, longitude: -80.6))?.absoluteString,
                       "https://maps.apple.com/directions?destination=28.104500,-80.583000&waypoint=28.050000,-80.600000&mode=driving")
    }

    // MARK: CarPlay pins

    func testRoutesTakeThePinsWhileChoosing() {
        let place = MapDestination(name: "Work", address: "1 Main St", latitude: 28.1, longitude: -80.6)
        let other = MapDestination(name: "Home", address: "", latitude: 28.3, longitude: -80.6)
        let at = NavCoordinate(latitude: 28.05, longitude: -80.6)
        let routes = [
            CarPlayMap.RouteChoice(name: "Via I-95", detail: "22 mi", isFastest: true, isMostEfficient: false, pin: at, via: nil),
            CarPlayMap.RouteChoice(name: "Via US-1", detail: "18 mi", isFastest: false, isMostEfficient: true, pin: at, via: at, note: "arrive with 62%"),
        ]
        let pins = CarPlayMap.pins(current: place, recents: [place, other], routes: routes, isGuiding: false, car: nil)
        XCTAssertEqual(pins.map(\.title), ["Most efficient", "Fastest", "Home"])
        XCTAssertEqual(pins[0].subtitle, "18 mi")
        XCTAssertEqual(pins[0].via, at)
        XCTAssertEqual(pins[0].note, "Via US-1\narrive with 62%")
        XCTAssertFalse(pins[0].offersComparison)
        XCTAssertTrue(pins[2].offersComparison)
        // Once driving, the choice is made.
        let driving = CarPlayMap.pins(current: place, recents: [], routes: routes, isGuiding: true, car: nil)
        XCTAssertEqual(driving.map(\.title), ["Work"])
    }

    func testARouteThatIsBothSaysSo() {
        let both = CarPlayMap.RouteChoice(name: "Via I-95", detail: "", isFastest: true, isMostEfficient: true, pin: NavCoordinate(latitude: 0, longitude: 0), via: nil)
        XCTAssertEqual(both.title, "Fastest and most efficient")
    }

    /// CarPlay shows about 25 characters under each route. With the road name
    /// first, the energy figure was cut off (CarPlay Simulator, Dec 26, 2026).
    func testCarPlayShowsEnergyAndArrivalWithinTheRow() {
        for use in ["13.7 kWh est.", "0.52 gal est."] {
            let row = CarPlayMap.RouteChoice.detail(use: use, arrival: "10:47 PM")
            XCTAssertTrue(row.hasPrefix(use), row)
            XCTAssertTrue(row.hasSuffix("10:47 PM"), row)
            XCTAssertLessThanOrEqual(row.count, 25, row)
        }
        XCTAssertEqual(CarPlayMap.RouteChoice.detail(use: nil, arrival: "4:47 PM"), "arrive 4:47 PM")
    }

    /// A route with no badge already has its road as the title.
    func testTheRoadIsNamedOnce() {
        let at = NavCoordinate(latitude: 0, longitude: 0)
        let plain = CarPlayMap.RouteChoice(name: "Via I-4", detail: "", isFastest: false, isMostEfficient: false, pin: at, via: at, note: "arrive with 62%")
        XCTAssertEqual(plain.title, "Via I-4")
        XCTAssertEqual(plain.summary, "arrive with 62%")
    }
}
