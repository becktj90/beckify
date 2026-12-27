@testable import BeckifyMath
import XCTest

/// Beckify used to start every new install as a Bolt EUV.
final class VehicleSetupTests: XCTestCase {
    func testANewInstallHasNoCar() {
        XCTAssertNil(VehicleSetup.profile(stored: nil, selection: nil))
        XCTAssertNil(VehicleSetup.profile(stored: "", selection: nil))
        XCTAssertNil(VehicleSetup.profile(stored: "a car from a newer version", selection: nil))
    }

    func testACarChosenBeforeIsKept() {
        for profile in VehicleProfile.allCases {
            XCTAssertEqual(VehicleSetup.profile(stored: profile.rawValue, selection: nil), profile)
        }
    }

    func testAChosenCarCountsWithoutAStoredProfile() {
        XCTAssertEqual(VehicleSetup.profile(stored: nil, selection: .catalog(id: "chevrolet-bolt-ev")), .boltEV)
    }

    /// Before a choice nothing may be planned with some other car's figures.
    func testTheStandInCarHasNoFigures() {
        XCTAssertNil(DrivePlanning.defaults(for: VehicleSetup.unknownCar))
        XCTAssertNil(VehicleSetup.unknownCar.spec)
        XCTAssertFalse(VehicleSetup.unknownCar.usesBoltPIDs)
    }

    func testWithoutACarNoRouteIsCalledEfficient() {
        let routes = [
            RouteEfficiency.Route(id: 0, distanceMeters: 40_000, travelTime: 1_500),
            RouteEfficiency.Route(id: 1, distanceMeters: 25_000, travelTime: 1_800),
        ]
        let insights = RouteEfficiency.compare(routes, economy: nil, supply: nil)
        XCTAssertEqual(insights.map(\.isFastest), [true, false])
        XCTAssertEqual(insights.map(\.isMostEfficient), [false, false])
        XCTAssertEqual(insights.map { $0.useText(units: .systemDefault(measurementSystem: "us")) }, [nil, nil])
    }

    /// The adapter sheet can switch the car type after a model was chosen. The
    /// old model's fuel and energy figures must not follow.
    func testAChosenCarStopsCountingWhenTheAdapterIsSetToAnotherKind() {
        let truck = VehicleSelection.catalog(id: "ram-1500")
        XCTAssertEqual(VehicleSetup.selection(truck, drivenAs: truck.obdProfile), truck)
        XCTAssertNil(VehicleSetup.selection(truck, drivenAs: .boltEV))
        XCTAssertNil(VehicleSetup.selection(nil, drivenAs: .boltEV))
        let economy = RouteEfficiency.economy(
            for: VehicleSetup.selection(truck, drivenAs: .boltEV), wattHoursPerMile: 251, layout: .ev
        )
        XCTAssertEqual(economy, RouteEfficiency.Economy(shape: .electric, wattHoursPerMile: 251))
    }
}
