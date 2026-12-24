import XCTest
@testable import BeckifyMath

/// The general vehicle catalog: coverage, per-vehicle parameters, the
/// custom-entry path, and how a selection feeds planning. The catalog is
/// the CarPlay vehicle story, so Tesla must never appear in it.
final class VehicleCatalogTests: XCTestCase {

    func testCatalogCoversEveryPowertrain() {
        for powertrain in VehiclePowertrain.allCases {
            XCTAssertFalse(
                VehicleCatalog.vehicles(for: powertrain).isEmpty,
                "catalog has no \(powertrain.title) vehicles"
            )
        }
        XCTAssertGreaterThanOrEqual(VehicleCatalog.all.count, 30)
    }

    func testCatalogIDsAreUnique() {
        let ids = VehicleCatalog.all.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
    }

    func testNoTeslaInCatalog() {
        for vehicle in VehicleCatalog.all {
            XCTAssertNotEqual(vehicle.make.lowercased(), "tesla", "\(vehicle.id) must not be in the CarPlay catalog")
        }
    }

    func testEveryEVCarriesElectricParameters() {
        for vehicle in VehicleCatalog.vehicles(for: .ev) {
            XCTAssertNotNil(vehicle.usableKWh, vehicle.id)
            XCTAssertNotNil(vehicle.whPerMile, vehicle.id)
            XCTAssertNotNil(vehicle.planningDefaults, vehicle.id)
            XCTAssertNil(vehicle.tankGallons, vehicle.id)
            XCTAssertNil(vehicle.fuelRangeMiles, vehicle.id)
        }
    }

    func testEveryFuelVehicleCarriesTankAndEconomy() {
        for powertrain in [VehiclePowertrain.plugInHybrid, .hybrid, .gasoline] {
            for vehicle in VehicleCatalog.vehicles(for: powertrain) {
                XCTAssertNotNil(vehicle.tankGallons, vehicle.id)
                XCTAssertNotNil(vehicle.mpgCombined, vehicle.id)
                XCTAssertNotNil(vehicle.fuelRangeMiles, vehicle.id)
                if let tank = vehicle.tankGallons, let mpg = vehicle.mpgCombined {
                    XCTAssertEqual(vehicle.fuelRangeMiles ?? 0, tank * mpg, accuracy: 0.001, vehicle.id)
                }
            }
        }
    }

    func testEveryPHEVCarriesBothSides() {
        for vehicle in VehicleCatalog.vehicles(for: .plugInHybrid) {
            XCTAssertNotNil(vehicle.usableKWh, vehicle.id)
            XCTAssertNotNil(vehicle.whPerMile, vehicle.id)
            XCTAssertNotNil(vehicle.planningDefaults, vehicle.id)
            XCTAssertNotNil(vehicle.fuelRangeMiles, vehicle.id)
        }
    }

    func testBoltEntriesUseTheBoltProfilesAndFigures() {
        let boltEV = VehicleCatalog.vehicle(id: "chevrolet-bolt-ev")
        XCTAssertEqual(boltEV?.obdProfile, .boltEV)
        XCTAssertEqual(boltEV?.planningDefaults?.usableKWh, 65)
        XCTAssertEqual(boltEV?.planningDefaults?.whPerMile, 251)
        let boltEUV = VehicleCatalog.vehicle(id: "chevrolet-bolt-euv")
        XCTAssertEqual(boltEUV?.obdProfile, .boltEUV)
        XCTAssertEqual(boltEUV?.planningDefaults?.whPerMile, 263)
        // Other EVs drive on the generic EV telemetry profile; fuel cars on generic.
        XCTAssertEqual(VehicleCatalog.vehicle(id: "kia-ev6")?.obdProfile, .genericEV)
        XCTAssertEqual(VehicleCatalog.vehicle(id: "honda-civic")?.obdProfile, .generic)
        XCTAssertEqual(VehicleCatalog.vehicle(id: "ram-1500")?.obdProfile, .ram1500_2026)
    }

    func testFuelRangeMath() {
        // Prius: 11.3 gal × 57 mpg.
        XCTAssertEqual(VehicleCatalog.vehicle(id: "toyota-prius")?.fuelRangeMiles ?? 0, 644.1, accuracy: 0.001)
    }

    func testSelectionResolvesCatalogEntry() {
        let selection = VehicleSelection.catalog(id: "ford-mustang-mach-e")
        XCTAssertEqual(selection.displayName, "Ford Mustang Mach-E")
        XCTAssertEqual(selection.obdProfile, .genericEV)
        XCTAssertEqual(selection.planningDefaults?.usableKWh, 88)
        XCTAssertEqual(selection.planningDefaults?.whPerMile, 293)
    }

    func testCustomVehicleSelection() {
        let custom = CustomVehicle(
            name: "Project Car", powertrain: .ev,
            usableKWh: 52, whPerMile: 289, maxChargeKW: 120
        )
        let selection = VehicleSelection.custom(custom)
        XCTAssertEqual(selection.displayName, "Project Car")
        XCTAssertEqual(selection.obdProfile, .genericEV)
        XCTAssertEqual(selection.planningDefaults?.usableKWh, 52)
        XCTAssertEqual(selection.planningDefaults?.whPerMile, 289)

        let customGas = VehicleSelection.custom(CustomVehicle(
            name: "Old Truck", powertrain: .gasoline, tankGallons: 20, mpgCombined: 15
        ))
        XCTAssertEqual(customGas.obdProfile, .generic)
        XCTAssertNil(customGas.planningDefaults)
        XCTAssertEqual(customGas.fuelRangeMiles ?? 0, 300, accuracy: 0.001)
    }

    func testSelectionCodableRoundTrip() throws {
        let selections: [VehicleSelection] = [
            .catalog(id: "hyundai-ioniq-5"),
            .custom(CustomVehicle(name: "X", powertrain: .plugInHybrid, usableKWh: 10, whPerMile: 300, tankGallons: 12, mpgCombined: 40)),
        ]
        for selection in selections {
            let data = try JSONEncoder().encode(selection)
            XCTAssertEqual(try JSONDecoder().decode(VehicleSelection.self, from: data), selection)
        }
    }

    /// Vehicle defaults sit between typed values and profile defaults, and
    /// two different vehicles produce different planning parameters.
    func testEffectivePlanningUsesVehicleDefaults() {
        let machE = VehicleCatalog.vehicle(id: "ford-mustang-mach-e")!.planningDefaults
        let effective = DrivePlanning.effective(
            typed: PlanningInputs(usableKWh: nil, whPerMile: nil),
            profile: .genericEV,
            vehicleDefaults: machE,
            measuredWhPerMile: nil
        )
        XCTAssertEqual(effective.inputs.usableKWh, 88)
        XCTAssertEqual(effective.inputs.whPerMile, 293)
        XCTAssertTrue(effective.usesDefaults)

        // A different vehicle, different parameters.
        let leaf = VehicleCatalog.vehicle(id: "nissan-leaf")!.planningDefaults
        let leafEffective = DrivePlanning.effective(
            typed: PlanningInputs(usableKWh: nil, whPerMile: nil),
            profile: .genericEV,
            vehicleDefaults: leaf,
            measuredWhPerMile: nil
        )
        XCTAssertEqual(leafEffective.inputs.usableKWh, 40)
        XCTAssertEqual(leafEffective.inputs.whPerMile, 268)
    }

    func testTypedAndMeasuredStillWinOverVehicleDefaults() {
        let machE = VehicleCatalog.vehicle(id: "ford-mustang-mach-e")!.planningDefaults
        let typed = DrivePlanning.effective(
            typed: PlanningInputs(usableKWh: 70, whPerMile: 310),
            profile: .genericEV,
            vehicleDefaults: machE,
            measuredWhPerMile: nil
        )
        XCTAssertEqual(typed.inputs.usableKWh, 70)
        XCTAssertEqual(typed.inputs.whPerMile, 310)
        XCTAssertFalse(typed.usesDefaults)

        let measured = DrivePlanning.effective(
            typed: PlanningInputs(usableKWh: nil, whPerMile: nil),
            profile: .genericEV,
            vehicleDefaults: machE,
            measuredWhPerMile: 275
        )
        XCTAssertEqual(measured.inputs.usableKWh, 88) // pack still from the vehicle
        XCTAssertEqual(measured.inputs.whPerMile, 275) // efficiency measured this trip
    }

    func testVehicleDefaultsBeatProfileDefaults() {
        // Profile says Bolt (65/251); the selected vehicle says otherwise.
        let kia = VehicleCatalog.vehicle(id: "kia-ev6")!.planningDefaults
        let effective = DrivePlanning.effective(
            typed: PlanningInputs(usableKWh: nil, whPerMile: nil),
            profile: .boltEV,
            vehicleDefaults: kia,
            measuredWhPerMile: nil
        )
        XCTAssertEqual(effective.inputs.usableKWh, 77.4)
        XCTAssertEqual(effective.inputs.whPerMile, 250)
    }
}
