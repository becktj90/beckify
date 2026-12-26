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
        let insights = RouteEfficiency.compare(routes, economy: nil, battery: nil)
        XCTAssertEqual(insights.map(\.isFastest), [true, false])
        XCTAssertEqual(insights.map(\.isMostEfficient), [false, false])
        XCTAssertEqual(insights.map(\.useText), [nil, nil])
    }
}
