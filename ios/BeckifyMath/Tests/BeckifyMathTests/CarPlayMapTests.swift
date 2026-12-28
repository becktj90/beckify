import XCTest
@testable import BeckifyMath

final class CarPlayMapTests: XCTestCase {
    private func place(_ name: String, _ latitude: Double = 28.1, address: String = "1 Main St") -> MapDestination {
        MapDestination(name: name, address: address, latitude: latitude, longitude: -80.6)
    }

    // MARK: Pins

    func testTheCurrentDestinationComesFirst() {
        let home = place("Home"), work = place("Work", 28.2)
        let pins = CarPlayMap.pins(current: work, recents: [home, work], routes: [], isGuiding: true, car: nil)
        XCTAssertEqual(pins.map(\.title), ["Work", "Home"])
        XCTAssertEqual(pins[1].subtitle, "1 Main St")
        XCTAssertEqual(pins.map(\.destination), [work, home])
    }

    func testTheCurrentDestinationShowsItsAddress() {
        XCTAssertEqual(CarPlayMap.pins(current: place("Work"), recents: [], routes: [], isGuiding: false, car: nil)[0].subtitle, "1 Main St")
    }

    func testPinsStayWithinCarPlaysLimit() {
        let many = (0..<20).map { place("P\($0)", Double($0)) }
        XCTAssertEqual(CarPlayMap.pins(current: nil, recents: many, routes: [], isGuiding: false, car: nil).count, 12)
    }

    func testWithNoPlacesTheCarIsShownAndSaysWhatToDo() {
        let car = NavCoordinate(latitude: 28, longitude: -80)
        let pins = CarPlayMap.pins(current: nil, recents: [], routes: [], isGuiding: false, car: car)
        XCTAssertEqual(pins.count, 1)
        XCTAssertNil(pins[0].destination)
        XCTAssertEqual(pins[0].coordinate, car)
        XCTAssertTrue(pins[0].subtitle.contains("iPhone"))
        XCTAssertTrue(CarPlayMap.pins(current: nil, recents: [], routes: [], isGuiding: false, car: nil).isEmpty)
    }

    /// CarPlay cut "Pick a place on your iPhone" to "Pick a place on your
    /// iP." and the hint under "You are here" to 26 characters (CarPlay
    /// Simulator, Dec 26, 2026).
    func testTheMapsWordsFitItsPanel() {
        let car = NavCoordinate(latitude: 28, longitude: -80)
        let empty = CarPlayMap.pins(current: nil, recents: [], routes: [], isGuiding: false, car: car)
        let places = CarPlayMap.pins(current: nil, recents: [place("Home")], routes: [], isGuiding: false, car: car)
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
        let pins = CarPlayMap.pins(current: place("Work"), recents: [], routes: [route], isGuiding: false, car: nil)
        XCTAssertEqual(pins.map(\.title), ["Most efficient", "Work"])
        XCTAssertEqual(pins.map(\.via), [route.via, nil])
        XCTAssertEqual(pins.map(\.offersComparison), [false, false])
    }

    func testALoneOrdinaryAlternativeComesAfterPlainDirections() {
        let pins = CarPlayMap.pins(current: place("Work"), recents: [], routes: [alternative(efficient: false)], isGuiding: false, car: nil)
        XCTAssertEqual(pins.map(\.title), ["Work", "Via US-1"])
    }

    func testALoneFastestRouteIsJustTheDestination() {
        let at = NavCoordinate(latitude: 28.15, longitude: -80.7)
        let fastest = CarPlayMap.RouteChoice(name: "Via I-95", detail: "", isFastest: true, isMostEfficient: true, pin: at, via: nil)
        let pins = CarPlayMap.pins(current: place("Work"), recents: [], routes: [fastest], isGuiding: false, car: nil)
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

    // MARK: Buttons

    /// Photographed in the Bolt, Dec 28, 2026: mid-trip, the card still
    /// offered Go to the place being driven to.
    func testDuringATripTheDestinationOffersToEndItAndNotToStartIt() {
        let work = place("Work"), home = place("Home", 28.3)
        let pins = CarPlayMap.pins(current: work, recents: [home], routes: [alternative(efficient: true)], isGuiding: true, car: nil)
        XCTAssertEqual(pins[0].buttons(canCompare: true), [.end, .appleMaps(work, via: nil)])
        XCTAssertEqual(pins[1].buttons(canCompare: true), [.go(home, routeID: nil), .compare(home)])
    }

    func testBeforeATripAPlaceOffersGo() {
        let work = place("Work")
        let pin = CarPlayMap.pins(current: nil, recents: [work], routes: [], isGuiding: false, car: nil)[0]
        XCTAssertEqual(pin.buttons(canCompare: true), [.go(work, routeID: nil), .compare(work)])
        XCTAssertEqual(pin.buttons(canCompare: false), [.go(work, routeID: nil), .appleMaps(work, via: nil)])
    }

    /// CarPlay looks a tap up by the button it drew. A refresh that brought
    /// new buttons left the ones on an open card dead, so equal buttons have
    /// to stay equal while the times and the charge around them change.
    func testARefreshOfTheTimesKeepsTheSameButtons() {
        let work = place("Work")
        func pins(_ note: String) -> [CarPlayMap.Pin] {
            CarPlayMap.pins(current: work, recents: [], routes: [], isGuiding: true, car: nil, note: note)
        }
        XCTAssertNotEqual(pins("49% left"), pins("48% left"))
        XCTAssertEqual(pins("49% left").map { $0.buttons(canCompare: true) }, pins("48% left").map { $0.buttons(canCompare: true) })
    }

    func testTheCarItselfHasNoButtonsAndSayingAnAddressHasOne() {
        let car = NavCoordinate(latitude: 28, longitude: -80)
        let here = CarPlayMap.pins(current: nil, recents: [], routes: [], isGuiding: false, car: car)
        XCTAssertEqual(here[0].buttons(canCompare: true), [])
        let speak = CarPlayMap.pins(current: nil, recents: [], routes: [], isGuiding: false, car: car, canSpeak: true)
        XCTAssertEqual(speak[0].buttons(canCompare: true), [.speak])
    }

    // MARK: Refresh rule

    /// A refresh closes the card the driver is reading, and CarPlay never says
    /// when a card is closed. So one just opened is left alone for a while.
    func testARoutineRefreshWaitsForACardTheDriverOpened() {
        let start = Date(timeIntervalSince1970: 1_000)
        func publishes(_ seconds: TimeInterval, changed: Bool = false) -> Bool {
            CarPlayMap.shouldPublish(since: start, now: start.addingTimeInterval(seconds), placesChanged: changed,
                                     cardOpened: start.addingTimeInterval(50))
        }
        XCTAssertFalse(publishes(60))
        XCTAssertFalse(publishes(169))
        XCTAssertTrue(publishes(170))
        XCTAssertTrue(publishes(60, changed: true))
    }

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
        let pins = CarPlayMap.pins(current: place, recents: [], routes: [], isGuiding: true, car: nil, note: "You'll make it · 68% left")
        XCTAssertEqual(pins[0].note, "You'll make it · 68% left")
    }
}
