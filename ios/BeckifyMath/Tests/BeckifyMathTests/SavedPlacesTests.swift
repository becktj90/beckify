import XCTest
@testable import BeckifyMath

final class SavedPlacesTests: XCTestCase {
    private func place(_ name: String, _ latitude: Double = 28.1) -> MapDestination {
        MapDestination(name: name, address: "\(name) St", latitude: latitude, longitude: -80.6)
    }
    private let car = NavCoordinate(latitude: 28, longitude: -80)

    // MARK: Saving

    func testHomeAndWorkTakeTheirOwnNamesAndKeepTheAddress() {
        var saved = SavedPlaces()
        saved.set(place("12 Oak St"), as: .home)
        saved.set(place("Acme", 28.2), as: .work)
        XCTAssertEqual(saved.all.map(\.name), ["Home", "Work"])
        XCTAssertEqual(saved.home?.address, "12 Oak St St")
        saved.set(place("9 Elm St", 28.3), as: .home)
        XCTAssertEqual(saved.home?.latitude, 28.3)
        saved.remove(.home)
        XCTAssertNil(saved.home)
        XCTAssertNotNil(saved.work)
    }

    func testOtherPlacesAreKeptOnceNewestFirstAndLimited() {
        var saved = SavedPlaces()
        for index in 0..<8 { saved.add(place("P\(index)", Double(index))) }
        saved.add(place("P6", 6))
        XCTAssertEqual(saved.others.count, SavedPlaces.othersKept)
        XCTAssertEqual(saved.others.map(\.name).prefix(2), ["P6", "P7"])
        XCTAssertTrue(saved.contains(place("P7", 7)))
        saved.remove(place("P7", 7))
        XCTAssertFalse(saved.contains(place("P7", 7)))
    }

    func testSavedPlacesSurviveARestart() throws {
        var saved = SavedPlaces()
        saved.set(place("12 Oak St"), as: .home)
        saved.add(place("Gym", 28.4))
        let data = try JSONEncoder().encode(saved)
        XCTAssertEqual(try JSONDecoder().decode(SavedPlaces.self, from: data), saved)
    }

    // MARK: The car's screen

    func testHomeAndWorkAreOnTheCarsScreenWithNothingChosen() {
        var saved = SavedPlaces()
        saved.set(place("a"), as: .home)
        saved.set(place("b", 28.2), as: .work)
        saved.add(place("Gym", 28.4))
        let pins = CarPlayMap.pins(current: nil, recents: [place("Cafe", 28.5)], routes: [], isGuiding: false, car: car, saved: saved, canSpeak: true)
        XCTAssertEqual(pins.map(\.title), ["Home", "Work", "Say an address", "Gym", "Cafe"])
        XCTAssertEqual(pins.map(\.speaks), [false, false, true, false, false])
        XCTAssertTrue(pins[0].offersComparison)
        XCTAssertEqual(CarPlayMap.title(pins, isRouting: false), "Where to?")
    }

    func testAPlaceIsNotListedTwice() {
        var saved = SavedPlaces()
        saved.set(place("a"), as: .home)
        let home = saved.home!
        let pins = CarPlayMap.pins(current: home, recents: [home], routes: [], isGuiding: false, car: car, saved: saved)
        XCTAssertEqual(pins.map(\.title), ["Home"])
    }

    func testSpeakingIsOfferedAtTheCarEvenWithNothingSaved() {
        let pins = CarPlayMap.pins(current: nil, recents: [], routes: [], isGuiding: false, car: car, canSpeak: true)
        XCTAssertEqual(pins.map(\.speaks), [true])
        XCTAssertEqual(pins[0].coordinate, car)
        XCTAssertNil(pins[0].destination)
        XCTAssertEqual(CarPlayMap.title(pins, isRouting: false), "Where to?")
        XCTAssertLessThanOrEqual(pins[0].subtitle.count, 26)
    }

    func testWithoutSpeechTheHintSaysWhatToDoOnThePhone() {
        let pins = CarPlayMap.pins(current: nil, recents: [], routes: [], isGuiding: false, car: car)
        XCTAssertEqual(pins[0].subtitle, "Set Home on your iPhone")
        XCTAssertFalse(pins[0].speaks)
    }

    // MARK: What was said

    func testWordsAroundAnAddressAreDropped() {
        let saved = SavedPlaces()
        for said in ["Navigate to 123 Main Street", "take me to 123 Main Street", "Please get directions to 123 Main Street.", "123 Main Street"] {
            XCTAssertEqual(SpokenPlace.interpret(said, saved: saved), .search("123 Main Street"), said)
        }
        XCTAssertEqual(SpokenPlace.interpret("Go Kart World", saved: saved), .search("Go Kart World"))
        XCTAssertEqual(SpokenPlace.interpret("Home Depot", saved: saved), .search("Home Depot"))
        XCTAssertEqual(SpokenPlace.interpret("  ", saved: saved), .nothing)
        XCTAssertEqual(SpokenPlace.interpret("navigate to", saved: saved), .nothing)
    }

    func testSavedNamesGoStraightThere() {
        var saved = SavedPlaces()
        saved.set(place("a"), as: .home)
        saved.add(place("Joe's Gym", 28.4))
        for said in ["Home", "take me home", "go home", "Navigate to my house"] {
            XCTAssertEqual(SpokenPlace.interpret(said, saved: saved), .place(saved.home!), said)
        }
        XCTAssertEqual(SpokenPlace.interpret("take me to joe’s gym", saved: saved), .place(saved.others[0]))
        XCTAssertEqual(SpokenPlace.interpret("go to work", saved: saved), .notSet(.work))
    }

    func testListeningEndsAfterAPauseButNotMidAddress() {
        XCTAssertFalse(SpokenPlace.isFinished(elapsed: 3, sinceLastWord: 1.0))
        XCTAssertTrue(SpokenPlace.isFinished(elapsed: 5, sinceLastWord: 2.0))
        XCTAssertFalse(SpokenPlace.isFinished(elapsed: 5, sinceLastWord: nil))
        XCTAssertTrue(SpokenPlace.isFinished(elapsed: 8, sinceLastWord: nil))
        XCTAssertTrue(SpokenPlace.isFinished(elapsed: 15, sinceLastWord: 0.1))
    }
}
