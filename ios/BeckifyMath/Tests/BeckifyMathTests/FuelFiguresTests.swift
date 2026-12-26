@testable import BeckifyMath
import XCTest

/// A car with a tank is shown gallons, never kWh.
final class FuelFiguresTests: XCTestCase {
    private let us = DriveUnitPreference(speed: .mph, temperature: .fahrenheit)
    private let metric = DriveUnitPreference(speed: .kmh, temperature: .celsius)

    private func truck(fuel: Double? = 50, tripKm: Double? = 32.18688, mpg: Double? = 20, tank: Double? = 26) -> DriveCarPlayTileInputs {
        DriveCarPlayTileInputs(layout: .powertrain, fuelPercent: fuel, tripKm: tripKm, milesPerGallon: mpg, tankGallons: tank)
    }

    private func reading(_ title: String, _ input: DriveCarPlayTileInputs, _ units: DriveUnitPreference) -> DriveCarPlayReading? {
        DriveCarPlayReadings.make(input, units: units, link: "").flatMap(\.rows).first { $0.title == title }
    }

    func testTheFuelGaugeSaysHowManyGallonsAreLeft() {
        XCTAssertEqual(DriveCarPlayTiles.fuel(truck(), units: us).note, "13.0 gal est.")
        XCTAssertEqual(DriveCarPlayTiles.fuel(truck(), units: metric).note, "49.2 L est.")
        XCTAssertEqual(DriveCarPlayTiles.fuel(truck(tank: nil), units: us).note, "In the tank")
        XCTAssertEqual(DriveCarPlayTiles.fuel(truck(fuel: 130), units: us).note, "In the tank")
    }

    func testTheReadingsShowEconomyAndFuelUsed() {
        XCTAssertEqual(reading("Economy", truck(), us)?.value, "20 mpg")
        XCTAssertEqual(reading("Fuel used", truck(), us)?.value, "1.00 gal")
        XCTAssertEqual(reading("Economy", truck(), metric)?.value, "11.8 L/100 km")
        XCTAssertEqual(reading("Fuel used", truck(), metric)?.value, "3.79 L")
    }

    func testNothingIsMadeUpWithoutTheCarsFigures() {
        XCTAssertNil(reading("Economy", truck(mpg: nil), us))
        XCTAssertNil(reading("Fuel used", truck(mpg: nil), us))
        XCTAssertNil(reading("Fuel used", truck(tripKm: nil), us))
        XCTAssertNil(reading("Fuel used", truck(mpg: 0), us))
    }

    func testAnOpenFuelGaugeShowsFuelFiguresFirst() {
        let labels = DriveCarPlayTiles.readouts(.fuel, truck(), units: us).map(\.label)
        XCTAssertEqual(labels, ["LEFT", "USED", "ECONOMY"])
        XCTAssertEqual(DriveCarPlayTiles.readouts(.fuel, truck(mpg: nil, tank: nil), units: us).map(\.label), ["TRIP", "AVG", "TOP"])
    }

    func testAGasCarNeverShowsElectricUnits() {
        let shown = DriveCarPlayReadings.make(truck(), units: us, link: "").flatMap(\.rows).map(\.value).joined(separator: " ")
        XCTAssertFalse(shown.contains("kWh") || shown.contains("Wh/"), shown)
    }

    /// It may be driving on its battery, so fuel used would be a guess.
    func testAPlugInHybridHasATankButNoFuelUsed() {
        let phev = VehicleSelection.catalog(id: VehicleCatalog.vehicles(for: .plugInHybrid)[0].id)
        XCTAssertNotNil(phev.tankGallons)
        XCTAssertNil(phev.drivingMPG)
        XCTAssertEqual(VehicleSelection.catalog(id: "ram-1500").drivingMPG, 20)
        XCTAssertNil(VehicleSelection.catalog(id: "chevrolet-bolt-ev").tankGallons)
    }

    func testRoutesInAGasCarAreInGallons() {
        let economy = RouteEfficiency.economy(for: .catalog(id: "ram-1500"), wattHoursPerMile: 300, layout: .powertrain)
        let routes = [RouteEfficiency.Route(id: 0, distanceMeters: 40_000, travelTime: 1_500)]
        XCTAssertEqual(RouteEfficiency.compare(routes, economy: economy, supply: nil)[0].useText(units: .systemDefault(measurementSystem: "us"))?.contains("gal"), true)
    }
}
