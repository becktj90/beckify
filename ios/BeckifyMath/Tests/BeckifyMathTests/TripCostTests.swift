@testable import BeckifyMath
import XCTest

final class TripCostTests: XCTestCase {
    private let us = DriveUnitPreference.systemDefault(measurementSystem: "us")
    private let metric = DriveUnitPreference.systemDefault(measurementSystem: "metric")
    private let routes = [
        RouteEfficiency.Route(id: 0, distanceMeters: 40_000, travelTime: 1_800),
        RouteEfficiency.Route(id: 1, distanceMeters: 48_000, travelTime: 1_600),
    ]

    func testAPriceIsReadHoweverItIsTyped() {
        XCTAssertEqual(EnergyPrices.parse("0.15"), 0.15)
        XCTAssertEqual(EnergyPrices.parse(" 0,15 "), 0.15)
        // Rupiah, won and dong prices run to thousands.
        XCTAssertEqual(EnergyPrices.parse("1500"), 1_500)
        XCTAssertEqual(EnergyPrices.parse("24500"), 24_500)
        for bad in ["", "abc", "-1", "0", "nan", "inf", "1e300"] {
            XCTAssertNil(EnergyPrices.parse(bad), bad)
        }
    }

    func testElectricityIsPricedByTheKilowattHour() throws {
        let car = RouteEfficiency.Economy(shape: .electric, wattHoursPerMile: 250)
        let prices = EnergyPrices(perKWh: 0.20, perFuelUnit: 3.50)
        for route in RouteEfficiency.compare(routes, economy: car, supply: nil) {
            XCTAssertEqual(try XCTUnwrap(route.cost(prices, units: us)), try XCTUnwrap(route.amount) * 0.20, accuracy: 1e-9)
        }
    }

    func testFuelIsPricedByTheGallonOrTheLiter() throws {
        let car = RouteEfficiency.Economy(shape: .engine, milesPerGallon: 25)
        let route = RouteEfficiency.compare(routes, economy: car, supply: nil)[0]
        let gallons = try XCTUnwrap(route.amount)
        let prices = EnergyPrices(perKWh: nil, perFuelUnit: 2)
        XCTAssertEqual(try XCTUnwrap(route.cost(prices, units: us)), gallons * 2, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(route.cost(prices, units: metric)), gallons * 3.785411784 * 2, accuracy: 1e-9)
    }

    func testNoPriceOrNoAmountMeansNoCost() {
        let ev = RouteEfficiency.Economy(shape: .electric, wattHoursPerMile: 250)
        let route = RouteEfficiency.compare(routes, economy: ev, supply: nil)[0]
        XCTAssertNil(route.cost(EnergyPrices(perKWh: nil, perFuelUnit: 3.5), units: us))
        let unknown = RouteEfficiency.compare(routes, economy: nil, supply: nil)[0]
        XCTAssertNil(unknown.cost(EnergyPrices(perKWh: 0.2, perFuelUnit: 3.5), units: us))
    }

    func testFinalApproachDoesNotDisplayZeroConsumption() {
        let leg = RouteEfficiency.Route(id: 0, distanceMeters: 100, travelTime: 8)
        let ev = RouteEfficiency.Economy(shape: .electric, wattHoursPerMile: 280)
        let gas = RouteEfficiency.Economy(shape: .engine, milesPerGallon: 30)
        let battery = RouteEfficiency.compare([leg], economy: ev, supply: nil)[0]
        let tank = RouteEfficiency.compare([leg], economy: gas, supply: nil)[0]
        XCTAssertEqual(battery.useText(units: us), "<0.1 kWh est.")
        XCTAssertEqual(tank.useText(units: us), "<0.01 gal est.")
        XCTAssertEqual(tank.useText(units: metric), "<0.1 L est.")
    }

    func testFuelUseFollowsTheUnits() throws {
        let car = RouteEfficiency.Economy(shape: .engine, milesPerGallon: 25)
        let route = RouteEfficiency.compare(routes, economy: car, supply: nil)[0]
        let gallons = try XCTUnwrap(route.amount)
        XCTAssertEqual(route.useText(units: us), String(format: "%.2f gal est.", gallons))
        XCTAssertEqual(route.useText(units: metric), String(format: "%.1f L est.", gallons * 3.785411784))
    }
}
