import XCTest
@testable import BeckifyMath

final class CarPlayMapTests: XCTestCase {
    private func place(_ name: String, _ latitude: Double = 28.1, address: String = "1 Main St") -> MapDestination {
        MapDestination(name: name, address: address, latitude: latitude, longitude: -80.6)
    }

    // MARK: Pins

    func testTheCurrentDestinationComesFirstWithItsProgress() {
        let home = place("Home"), work = place("Work", 28.2)
        let pins = CarPlayMap.pins(current: work, recents: [home, work], routes: [], progress: "12 mi, arrive 3:40 PM", car: nil)
        XCTAssertEqual(pins.map(\.title), ["Work", "Home"])
        XCTAssertEqual(pins[0].subtitle, "12 mi, arrive 3:40 PM")
        XCTAssertEqual(pins[1].subtitle, "1 Main St")
        XCTAssertEqual(pins.map(\.destination), [work, home])
    }

    func testWithoutProgressTheCurrentDestinationShowsItsAddress() {
        XCTAssertEqual(CarPlayMap.pins(current: place("Work"), recents: [], routes: [], progress: nil, car: nil)[0].subtitle, "1 Main St")
    }

    func testPinsStayWithinCarPlaysLimit() {
        let many = (0..<20).map { place("P\($0)", Double($0)) }
        XCTAssertEqual(CarPlayMap.pins(current: nil, recents: many, routes: [], progress: nil, car: nil).count, 12)
    }

    func testWithNoPlacesTheCarIsShownAndSaysWhatToDo() {
        let car = NavCoordinate(latitude: 28, longitude: -80)
        let pins = CarPlayMap.pins(current: nil, recents: [], routes: [], progress: nil, car: car)
        XCTAssertEqual(pins.count, 1)
        XCTAssertNil(pins[0].destination)
        XCTAssertEqual(pins[0].coordinate, car)
        XCTAssertTrue(pins[0].subtitle.contains("iPhone"))
        XCTAssertTrue(CarPlayMap.pins(current: nil, recents: [], routes: [], progress: nil, car: nil).isEmpty)
    }

    /// CarPlay cut "Pick a place on your iPhone" to "Pick a place on your
    /// iP." and the hint under "You are here" to 26 characters (CarPlay
    /// Simulator, Dec 26, 2026).
    func testTheMapsWordsFitItsPanel() {
        let car = NavCoordinate(latitude: 28, longitude: -80)
        let empty = CarPlayMap.pins(current: nil, recents: [], routes: [], progress: nil, car: car)
        let places = CarPlayMap.pins(current: nil, recents: [place("Home")], routes: [], progress: nil, car: car)
        XCTAssertEqual(CarPlayMap.title(empty, isRouting: false), "No destination")
        XCTAssertEqual(CarPlayMap.title(places, isRouting: false), "Where to?")
        XCTAssertEqual(CarPlayMap.title(places, isRouting: true), "Finding routes…")
        XCTAssertLessThanOrEqual(empty[0].subtitle.count, 25)
    }

    // MARK: One route left

    /// Two routes that nearly overlap can't be told apart by Apple Maps, which
    /// can leave a single alternative to offer.
    private func alternative(efficient: Bool) -> CarPlayMap.RouteChoice {
        let at = NavCoordinate(latitude: 28.15, longitude: -80.7)
        return CarPlayMap.RouteChoice(name: "Via US-1", detail: "", isFastest: false, isMostEfficient: efficient, pin: at, via: at)
    }

    func testALoneEfficientRouteIsOfferedAheadOfPlainDirections() {
        let route = alternative(efficient: true)
        let pins = CarPlayMap.pins(current: place("Work"), recents: [], routes: [route], progress: nil, car: nil)
        XCTAssertEqual(pins.map(\.title), ["Most efficient", "Work"])
        XCTAssertEqual(pins.map(\.via), [route.via, nil])
        XCTAssertEqual(pins.map(\.offersComparison), [false, false])
    }

    func testALoneOrdinaryAlternativeComesAfterPlainDirections() {
        let pins = CarPlayMap.pins(current: place("Work"), recents: [], routes: [alternative(efficient: false)], progress: nil, car: nil)
        XCTAssertEqual(pins.map(\.title), ["Work", "Via US-1"])
    }

    func testALoneFastestRouteIsJustTheDestination() {
        let at = NavCoordinate(latitude: 28.15, longitude: -80.7)
        let fastest = CarPlayMap.RouteChoice(name: "Via I-95", detail: "", isFastest: true, isMostEfficient: true, pin: at, via: nil)
        let pins = CarPlayMap.pins(current: place("Work"), recents: [], routes: [fastest], progress: nil, car: nil)
        XCTAssertEqual(pins.map(\.title), ["Work"])
    }

    // MARK: Recents

    func testRecentsAreNewestFirstWithoutRepeats() {
        var recents: [MapDestination] = []
        for index in 0..<10 { recents = CarPlayMap.recents(recents, adding: place("P\(index)", Double(index))) }
        recents = CarPlayMap.recents(recents, adding: place("P5", 5))
        XCTAssertEqual(recents.map(\.name), ["P5", "P9", "P8", "P7", "P6", "P4"])
    }

    func testTheSamePlaceIsRecognisedDespiteATinyCoordinateShift() {
        let recents = CarPlayMap.recents([place("Cafe", 28.10000)], adding: place("Cafe", 28.10002))
        XCTAssertEqual(recents.count, 1)
    }

    func testTwoBranchesOfOneShopStaySeparate() {
        XCTAssertEqual(CarPlayMap.recents([place("Cafe", 28.1)], adding: place("Cafe", 28.2)).count, 2)
    }

    // MARK: Directions link

    func testDirectionsOpenAppleMapsForDriving() {
        let url = MapDestination(name: "A & B", address: "", latitude: 28.1045, longitude: -80.583).directionsURL
        XCTAssertEqual(url?.absoluteString, "maps://?daddr=28.104500,-80.583000&dirflg=d")
    }

    // MARK: Refresh rule

    func testPinsRefreshAtMostOnceAMinuteUnlessThePlacesChange() {
        let start = Date(timeIntervalSince1970: 1_000)
        XCTAssertTrue(CarPlayMap.shouldPublish(since: nil, now: start, placesChanged: false))
        XCTAssertFalse(CarPlayMap.shouldPublish(since: start, now: start.addingTimeInterval(59), placesChanged: false))
        XCTAssertTrue(CarPlayMap.shouldPublish(since: start, now: start.addingTimeInterval(60), placesChanged: false))
        XCTAssertTrue(CarPlayMap.shouldPublish(since: start, now: start.addingTimeInterval(5), placesChanged: true))
        XCTAssertTrue(CarPlayMap.shouldPublish(since: start, now: start.addingTimeInterval(-30), placesChanged: false))
    }

    func testTheDestinationSaysWhetherYouWillMakeIt() {
        let place = MapDestination(name: "Home", address: "1 Main St", latitude: 40, longitude: -75)
        let pins = CarPlayMap.pins(current: place, recents: [], routes: [], progress: "12.3 mi, arrive 3:40 PM", car: nil, note: "You'll make it · 68% left")
        XCTAssertEqual(pins[0].note, "You'll make it · 68% left")
    }
}
