import XCTest
@testable import BeckifyMath

final class CarPlayVehiclePickerTests: XCTestCase {
    private typealias Picker = CarPlayVehiclePicker
    private let bolt = VehicleSelection.catalog(id: "chevrolet-bolt-ev")
    private let ram = VehicleSelection.catalog(id: "ram-1500")

    private func rows(_ step: Picker.Step, current: VehicleSelection? = nil, recents: [VehicleSelection] = [], limit: Int = 12) -> [Picker.Row] {
        Picker.rows(step, current: current, recents: recents, limit: limit)
    }

    /// Taps every row that opens another list and gathers what can be chosen.
    private func reachable(limit: Int) -> Set<String> {
        var seen: Set<Picker.Step> = [], queue: [Picker.Step] = [.home], found: Set<String> = []
        while let step = queue.popLast() {
            guard seen.insert(step).inserted else { continue }
            let rows = rows(step, limit: limit)
            XCTAssertLessThanOrEqual(rows.count, limit, "\(step)")
            for row in rows {
                switch row.action {
                case .open(let next): queue.append(next)
                case .choose(.catalog(let id)): found.insert(id)
                case .choose(.custom), .none: break
                }
            }
        }
        return found
    }

    /// The phone's map names the car Beckify assumes until one is chosen, so
    /// CarPlay must not say there is none.
    func testBeforeAChoiceTheAssumedCarIsNamed() {
        let home = CarPlayVehiclePicker.rows(.home, current: nil, assumed: "Bolt EV", recents: [], limit: 12)
        XCTAssertEqual(home[0].title, "Bolt EV")
        XCTAssertEqual(home[0].detail, "Assumed until you choose your car")
        XCTAssertNil(home[0].action)
        XCTAssertFalse(home[0].isCurrent)
    }

    func testEveryCatalogVehicleCanBeChosenWithinCarPlaysRowLimit() {
        let all = Set(VehicleCatalog.all.map(\.id))
        for limit in [4, 6, 12, 24, 100] {
            XCTAssertEqual(reachable(limit: limit), all, "limit \(limit)")
        }
    }

    func testHomeShowsTheCurrentCarWithItsSpecs() {
        let first = rows(.home, current: bolt)[0]
        XCTAssertEqual(first.title, "Chevrolet Bolt EV")
        XCTAssertEqual(first.detail, "65 kWh · 251 Wh/mi · 55 kW charging")
        XCTAssertTrue(first.isCurrent)
        XCTAssertNil(first.action)
    }

    func testHomeWithoutACarSaysSo() {
        let home = rows(.home)
        XCTAssertEqual(home[0].title, "No car chosen")
        XCTAssertFalse(home[0].isCurrent)
        XCTAssertEqual(home[1].action, .open(.makes(page: 0)))
    }

    func testRecentCarsAreOneTapAwayAndDoNotRepeatTheCurrentOne() {
        let mine = VehicleSelection.custom(CustomVehicle(name: "Old truck", powertrain: .gasoline, tankGallons: 25, mpgCombined: 15))
        let choices = rows(.home, current: bolt, recents: [bolt, ram, mine]).compactMap { row -> VehicleSelection? in
            if case .choose(let selection)? = row.action { return selection }
            return nil
        }
        XCTAssertEqual(choices, [ram, mine])
    }

    func testMakesAndModelsLeadBack() {
        XCTAssertEqual(rows(.makes(page: 0))[0].action, .open(.home))
        XCTAssertEqual(rows(.makes(page: 1))[0].action, .open(.makes(page: 0)))
        let makePage = Picker.page(ofMake: "Toyota", limit: 6)
        XCTAssertGreaterThan(makePage, 0)
        XCTAssertEqual(rows(.models(make: "Toyota", page: 0), limit: 6)[0].action, .open(.makes(page: makePage)))
    }

    func testTheCurrentCarIsMarkedInItsList() {
        let marked = rows(.models(make: "Chevrolet", page: 0), current: bolt).filter(\.isCurrent)
        XCTAssertEqual(marked.map(\.title), ["Bolt EV"])
        XCTAssertEqual(marked.map(\.detail), ["2020–2023 · Electric"])
    }

    func testAPagePastTheEndIsStillUsable() {
        XCTAssertFalse(rows(.makes(page: 99)).isEmpty)
        XCTAssertEqual(rows(.models(make: "Nobody", page: 0)).count, 1)
    }

    // MARK: Recents

    func testRecentsKeepTheNewestFirstWithoutRepeats() {
        var recents: [VehicleSelection] = []
        for id in ["a", "b", "a", "c", "d", "e"] { recents = Picker.recents(recents, adding: .catalog(id: id)) }
        XCTAssertEqual(recents, ["e", "d", "c", "a"].map { .catalog(id: $0) })
    }

    func testEditingACustomCarReplacesItInRecents() {
        let old = VehicleSelection.custom(CustomVehicle(name: "Truck", powertrain: .gasoline, tankGallons: 20, mpgCombined: 15))
        let new = VehicleSelection.custom(CustomVehicle(name: "Truck", powertrain: .gasoline, tankGallons: 25, mpgCombined: 15))
        XCTAssertEqual(Picker.recents([old, bolt], adding: new), [new, bolt])
    }

    // MARK: Fuel range

    func testFuelRangeIsTheShareOfAFullTank() {
        XCTAssertEqual(DrivePlanning.fuelRangeMiles(fuelPercent: 50, fullTankMiles: ram.fuelRangeMiles) ?? 0, 260, accuracy: 0.001)
        XCTAssertEqual(DrivePlanning.fuelRangeMiles(fuelPercent: 0, fullTankMiles: 520), 0)
    }

    func testFuelRangeNeedsBothRealFigures() {
        XCTAssertNil(DrivePlanning.fuelRangeMiles(fuelPercent: nil, fullTankMiles: 520))
        XCTAssertNil(DrivePlanning.fuelRangeMiles(fuelPercent: 50, fullTankMiles: bolt.fuelRangeMiles))
        XCTAssertNil(DrivePlanning.fuelRangeMiles(fuelPercent: 101, fullTankMiles: 520))
        XCTAssertNil(DrivePlanning.fuelRangeMiles(fuelPercent: .nan, fullTankMiles: 520))
    }

    func testAGasCarShowsItsFuelRangeInGaugesAndReadings() {
        let us = DriveUnitPreference.systemDefault(measurementSystem: "us")
        func titles(range: Double?) -> (tiles: [DriveCarPlayTile.Kind], readings: [String]) {
            let input = DriveCarPlayTileInputs(layout: .powertrain, speedKph: 90, speedSource: "OBD", rangeMiles: range, fuelPercent: 50, planningUsesDefaults: range != nil)
            return (DriveCarPlayTiles.makePhoneFirst(input, units: us).map(\.kind),
                    DriveCarPlayReadings.makePhoneFirst(input, units: us, link: "Live").flatMap(\.rows).map(\.title))
        }
        XCTAssertTrue(titles(range: 260).tiles.contains(.range))
        XCTAssertTrue(titles(range: 260).readings.contains("Range"))
        XCTAssertFalse(titles(range: nil).readings.contains("Range"))
    }
}
