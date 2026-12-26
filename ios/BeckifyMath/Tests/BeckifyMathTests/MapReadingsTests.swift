@testable import BeckifyMath
import XCTest

final class MapReadingsTests: XCTestCase {
    private let us = DriveUnitPreference.systemDefault(measurementSystem: "us")
    private let truck = DriveCarPlayTileInputs(layout: .powertrain, speedKph: 90, speedSource: "OBD", coolantC: 90, fuelPercent: 50, tankGallons: 26)

    func testNothingChosenLeavesTheMapToDecide() {
        XCTAssertNil(MapReadings().chosen)
        XCTAssertNil(MapReadings(saved: nil).chosen)
        XCTAssertNil(MapReadings().tiles(truck, units: us))
    }

    func testChosenReadingsShowInTheOrderPicked() {
        var readings = MapReadings()
        readings.toggle(.fuel)
        readings.toggle(.coolant)
        let tiles = readings.tiles(truck, units: us) ?? []
        XCTAssertEqual(tiles.map(\.kind), [.fuel, .coolant])
        XCTAssertEqual(tiles[0].note, "13.0 gal est.")
        readings.toggle(.fuel)
        XCTAssertEqual(readings.chosen, [.coolant])
    }

    func testAReadingTheCarDoesNotSendStaysAsADash() {
        var readings = MapReadings()
        readings.toggle(.rpm)
        XCTAssertEqual(readings.tiles(truck, units: us)?.map(\.value), ["—"])
    }

    func testEveryOfferedReadingBuildsItsOwnTile() {
        for layout in [DriveLayout.ev, .evStandard, .powertrain] {
            let offered = MapReadings.offered(for: layout)
            XCTAssertEqual(Set(offered).count, offered.count)
            XCTAssertFalse(offered.contains(.speed), "speed is always shown")
            for kind in offered {
                var readings = MapReadings()
                readings.toggle(kind)
                XCTAssertEqual(readings.tiles(DriveCarPlayTileInputs(layout: layout), units: us)?.map(\.kind), [kind])
            }
        }
        XCTAssertFalse(MapReadings.offered(for: .ev).contains(.fuel))
        XCTAssertFalse(MapReadings.offered(for: .powertrain).contains(.charge))
    }

    func testOnlySoManyFit() {
        var readings = MapReadings()
        let offered = MapReadings.offered(for: .ev)
        XCTAssertGreaterThan(offered.count, MapReadings.limit)
        offered.forEach { readings.toggle($0) }
        XCTAssertEqual(readings.chosen, Array(offered.prefix(MapReadings.limit)))
        XCTAssertTrue(readings.isFull)
    }

    func testTheChoiceIsSavedAndUnknownNamesAreDropped() {
        var readings = MapReadings()
        readings.toggle(.skill)
        readings.toggle(.range)
        XCTAssertEqual(MapReadings(saved: readings.saved), readings)
        XCTAssertEqual(MapReadings(saved: "skill,hologram,range,skill,speed").chosen, [.skill, .range])
        readings.toggle(.skill)
        readings.toggle(.range)
        XCTAssertEqual(MapReadings(saved: readings.saved).chosen, [], "speed on its own is a choice too")
        readings.useAutomatic()
        XCTAssertNil(readings.saved)
    }

    func testMovingChangesTheOrder() {
        var readings = MapReadings()
        [.fuel, .coolant, .range].forEach { readings.toggle($0) }
        readings.move(from: IndexSet(integer: 2), to: 0)
        XCTAssertEqual(readings.chosen, [.range, .fuel, .coolant])
        readings.move(from: IndexSet(integer: 0), to: 3)
        XCTAssertEqual(readings.chosen, [.fuel, .coolant, .range])
        readings.move(from: IndexSet(integer: 9), to: 0)
        XCTAssertEqual(readings.chosen, [.fuel, .coolant, .range])
    }
}
