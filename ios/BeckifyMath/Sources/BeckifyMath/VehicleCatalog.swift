import Foundation

/// The general vehicle-selection layer: any car a Beckify driver might
/// plug an adapter into, not one owner's garage. The catalog covers
/// CarPlay-capable vehicles across powertrains; a custom entry covers
/// everything else. Tesla is deliberately absent — Tesla does not support
/// CarPlay, so no Tesla belongs in this catalog. (The Model Y keeps its
/// phone-only, GPS-only `VehicleProfile` for use without CarPlay.)
///
/// Figures are published EPA / manufacturer planning defaults in the same
/// spirit as `DrivePlanning.defaults(for:)`: shown as defaults, never as
/// measured, and always overridable by typed values or a custom entry.
/// Wh/mi for EVs is derived the way the existing Bolt defaults are:
/// usable kWh × 1000 ÷ EPA range.
public enum VehiclePowertrain: String, Codable, Sendable, CaseIterable {
    case ev
    case plugInHybrid
    case hybrid
    case gasoline

    public var title: String {
        switch self {
        case .ev: return "Electric"
        case .plugInHybrid: return "Plug-in hybrid"
        case .hybrid: return "Hybrid"
        case .gasoline: return "Gasoline"
        }
    }

    /// Whether this powertrain has a traction battery the planning math uses.
    public var hasTractionBattery: Bool {
        self == .ev || self == .plugInHybrid
    }

    /// Whether this powertrain burns fuel (tank size / mpg apply).
    public var hasFuelTank: Bool {
        self != .ev
    }
}

public struct CatalogVehicle: Identifiable, Equatable, Sendable {
    public let id: String
    public let make: String
    public let model: String
    /// Model years the entry covers, as printed ("2020–2023").
    public let years: String
    public let powertrain: VehiclePowertrain
    /// Usable traction-battery capacity (EV / PHEV electric side).
    public let usableKWh: Double?
    /// Planning consumption for the electric side, Wh/mi.
    public let whPerMile: Double?
    /// Fuel tank size in US gallons (anything with a tank).
    public let tankGallons: Double?
    /// Combined EPA mpg on fuel (anything with a tank).
    public let mpgCombined: Double?
    /// Peak charge rate in kW: DC fast charge for EVs, AC onboard rate
    /// for plug-in hybrids. Nil where the figure is not published here.
    public let maxChargeKW: Double?
    /// The OBD telemetry profile this vehicle drives with. Telemetry
    /// availability still comes from the connection and the signals the
    /// car actually exposes — never from this mapping alone.
    public let obdProfile: VehicleProfile

    public init(
        id: String, make: String, model: String, years: String,
        powertrain: VehiclePowertrain,
        usableKWh: Double?, whPerMile: Double?,
        tankGallons: Double?, mpgCombined: Double?,
        maxChargeKW: Double?, obdProfile: VehicleProfile
    ) {
        self.id = id
        self.make = make
        self.model = model
        self.years = years
        self.powertrain = powertrain
        self.usableKWh = usableKWh
        self.whPerMile = whPerMile
        self.tankGallons = tankGallons
        self.mpgCombined = mpgCombined
        self.maxChargeKW = maxChargeKW
        self.obdProfile = obdProfile
    }

    public var displayName: String { "\(make) \(model)" }

    /// Planning defaults for the electric side, when both figures exist.
    public var planningDefaults: DrivePlanning.Defaults? {
        guard let usableKWh, let whPerMile else { return nil }
        return DrivePlanning.Defaults(
            usableKWh: usableKWh,
            whPerMile: whPerMile,
            source: "\(displayName): \(Self.trimmed(usableKWh)) kWh, \(Self.trimmed(whPerMile)) Wh/mi default"
        )
    }

    /// Fuel range on a full tank, miles. Nil without both fuel figures.
    public var fuelRangeMiles: Double? {
        guard let tankGallons, let mpgCombined else { return nil }
        return tankGallons * mpgCombined
    }

    /// One-line figure summary for list rows: the numbers that differ
    /// per vehicle, in the units each powertrain plans with.
    public var detailLine: String {
        var parts: [String] = []
        if let usableKWh, let whPerMile {
            parts.append("\(Self.trimmed(usableKWh)) kWh · \(Self.trimmed(whPerMile)) Wh/mi")
        }
        if let tankGallons, let mpgCombined {
            parts.append("\(Self.trimmed(tankGallons)) gal · \(Self.trimmed(mpgCombined)) mpg")
        }
        if let maxChargeKW {
            parts.append("\(Self.trimmed(maxChargeKW)) kW charging")
        }
        return parts.joined(separator: " · ")
    }

    public static func trimmed(_ value: Double) -> String {
        guard value.isFinite else { return String(value) }
        if value.rounded() == value, let whole = Int(exactly: value.rounded()) {
            return String(whole)
        }
        return String(value)
    }
}

/// A vehicle the driver defines themselves, so "any car" holds even when
/// a model is not in the catalog. Same parameter set as a catalog entry.
public struct CustomVehicle: Codable, Equatable, Sendable {
    public var name: String
    public var powertrain: VehiclePowertrain
    public var usableKWh: Double?
    public var whPerMile: Double?
    public var tankGallons: Double?
    public var mpgCombined: Double?
    public var maxChargeKW: Double?

    public init(
        name: String, powertrain: VehiclePowertrain,
        usableKWh: Double? = nil, whPerMile: Double? = nil,
        tankGallons: Double? = nil, mpgCombined: Double? = nil,
        maxChargeKW: Double? = nil
    ) {
        self.name = name
        self.powertrain = powertrain
        self.usableKWh = usableKWh
        self.whPerMile = whPerMile
        self.tankGallons = tankGallons
        self.mpgCombined = mpgCombined
        self.maxChargeKW = maxChargeKW
    }

    public var obdProfile: VehicleProfile {
        powertrain == .ev ? .genericEV : .generic
    }

    public var planningDefaults: DrivePlanning.Defaults? {
        guard let usableKWh, let whPerMile else { return nil }
        return DrivePlanning.Defaults(
            usableKWh: usableKWh,
            whPerMile: whPerMile,
            source: "\(name): \(CatalogVehicle.trimmed(usableKWh)) kWh, \(CatalogVehicle.trimmed(whPerMile)) Wh/mi (custom)"
        )
    }

    public var fuelRangeMiles: Double? {
        guard let tankGallons, let mpgCombined else { return nil }
        return tankGallons * mpgCombined
    }

    public var detailLine: String {
        var parts: [String] = [powertrain.title]
        if let usableKWh, let whPerMile {
            parts.append("\(CatalogVehicle.trimmed(usableKWh)) kWh · \(CatalogVehicle.trimmed(whPerMile)) Wh/mi")
        }
        if let tankGallons, let mpgCombined {
            parts.append("\(CatalogVehicle.trimmed(tankGallons)) gal · \(CatalogVehicle.trimmed(mpgCombined)) mpg")
        }
        return parts.joined(separator: " · ")
    }
}

/// The driver's vehicle choice: a catalog entry or their own custom one.
/// Persisted by the app; resolved here so every surface (dashboard, map,
/// CarPlay planning) reads the same parameters for the same choice.
public enum VehicleSelection: Codable, Equatable, Sendable {
    case catalog(id: String)
    case custom(CustomVehicle)

    public var displayName: String {
        switch self {
        case .catalog(let id):
            return VehicleCatalog.vehicle(id: id)?.displayName ?? "Vehicle"
        case .custom(let vehicle):
            return vehicle.name
        }
    }

    public var powertrain: VehiclePowertrain? {
        switch self {
        case .catalog(let id): return VehicleCatalog.vehicle(id: id)?.powertrain
        case .custom(let vehicle): return vehicle.powertrain
        }
    }

    public var obdProfile: VehicleProfile {
        switch self {
        case .catalog(let id):
            return VehicleCatalog.vehicle(id: id)?.obdProfile ?? .generic
        case .custom(let vehicle):
            return vehicle.obdProfile
        }
    }

    public var planningDefaults: DrivePlanning.Defaults? {
        switch self {
        case .catalog(let id): return VehicleCatalog.vehicle(id: id)?.planningDefaults
        case .custom(let vehicle): return vehicle.planningDefaults
        }
    }

    public var fuelRangeMiles: Double? {
        switch self {
        case .catalog(let id): return VehicleCatalog.vehicle(id: id)?.fuelRangeMiles
        case .custom(let vehicle): return vehicle.fuelRangeMiles
        }
    }

    public var tankGallons: Double? {
        switch self {
        case .catalog(let id): return VehicleCatalog.vehicle(id: id)?.tankGallons
        case .custom(let vehicle): return vehicle.tankGallons
        }
    }

    /// Published mpg, only for a car that always drives on fuel.
    public var drivingMPG: Double? {
        powertrain == .gasoline || powertrain == .hybrid ? mpgCombined : nil
    }

    public var mpgCombined: Double? {
        switch self {
        case .catalog(let id): return VehicleCatalog.vehicle(id: id)?.mpgCombined
        case .custom(let vehicle): return vehicle.mpgCombined
        }
    }

    public var detailLine: String {
        switch self {
        case .catalog(let id): return VehicleCatalog.vehicle(id: id)?.detailLine ?? ""
        case .custom(let vehicle): return vehicle.detailLine
        }
    }
}

public enum VehicleCatalog {
    public static func vehicle(id: String) -> CatalogVehicle? {
        all.first { $0.id == id }
    }

    public static func vehicles(for powertrain: VehiclePowertrain) -> [CatalogVehicle] {
        all.filter { $0.powertrain == powertrain }
    }

    /// Every make once, A to Z.
    public static let makes: [String] = Set(all.map(\.make)).sorted()

    /// One make's vehicles, A to Z by model.
    public static func vehicles(make: String) -> [CatalogVehicle] {
        all.filter { $0.make == make }.sorted { $0.model < $1.model }
    }

    private static func ev(
        _ id: String, _ make: String, _ model: String, _ years: String,
        kWh: Double, whPerMile: Double, chargeKW: Double,
        profile: VehicleProfile = .genericEV
    ) -> CatalogVehicle {
        CatalogVehicle(
            id: id, make: make, model: model, years: years, powertrain: .ev,
            usableKWh: kWh, whPerMile: whPerMile,
            tankGallons: nil, mpgCombined: nil,
            maxChargeKW: chargeKW, obdProfile: profile
        )
    }

    private static func phev(
        _ id: String, _ make: String, _ model: String, _ years: String,
        kWh: Double, whPerMile: Double, tank: Double, mpg: Double, chargeKW: Double
    ) -> CatalogVehicle {
        CatalogVehicle(
            id: id, make: make, model: model, years: years, powertrain: .plugInHybrid,
            usableKWh: kWh, whPerMile: whPerMile,
            tankGallons: tank, mpgCombined: mpg,
            maxChargeKW: chargeKW, obdProfile: .generic
        )
    }

    private static func fuel(
        _ id: String, _ make: String, _ model: String, _ years: String,
        powertrain: VehiclePowertrain, tank: Double, mpg: Double,
        profile: VehicleProfile = .generic
    ) -> CatalogVehicle {
        CatalogVehicle(
            id: id, make: make, model: model, years: years, powertrain: powertrain,
            usableKWh: nil, whPerMile: nil,
            tankGallons: tank, mpgCombined: mpg,
            maxChargeKW: nil, obdProfile: profile
        )
    }

    /// Every catalog entry. All are CarPlay-capable vehicles; figures are
    /// published planning defaults (see the type note above).
    public static let all: [CatalogVehicle] = [
        // Electric
        ev("chevrolet-bolt-ev", "Chevrolet", "Bolt EV", "2020–2023", kWh: 65, whPerMile: 251, chargeKW: 55, profile: .boltEV),
        ev("chevrolet-bolt-euv", "Chevrolet", "Bolt EUV", "2022–2023", kWh: 65, whPerMile: 263, chargeKW: 55, profile: .boltEUV),
        ev("chevrolet-equinox-ev", "Chevrolet", "Equinox EV", "2024–2026", kWh: 85, whPerMile: 266, chargeKW: 150),
        ev("chevrolet-blazer-ev", "Chevrolet", "Blazer EV", "2024–2026", kWh: 85, whPerMile: 300, chargeKW: 150),
        ev("chevrolet-silverado-ev", "Chevrolet", "Silverado EV", "2024–2026", kWh: 205, whPerMile: 429, chargeKW: 350),
        ev("ford-mustang-mach-e", "Ford", "Mustang Mach-E", "2021–2026", kWh: 88, whPerMile: 293, chargeKW: 150),
        ev("ford-f150-lightning", "Ford", "F-150 Lightning", "2022–2026", kWh: 131, whPerMile: 409, chargeKW: 155),
        ev("hyundai-ioniq-5", "Hyundai", "Ioniq 5", "2022–2026", kWh: 77.4, whPerMile: 255, chargeKW: 235),
        ev("hyundai-kona-electric", "Hyundai", "Kona Electric", "2019–2026", kWh: 64, whPerMile: 248, chargeKW: 100),
        ev("kia-ev6", "Kia", "EV6", "2022–2026", kWh: 77.4, whPerMile: 250, chargeKW: 235),
        ev("kia-niro-ev", "Kia", "Niro EV", "2019–2026", kWh: 64.8, whPerMile: 256, chargeKW: 85),
        ev("nissan-leaf", "Nissan", "Leaf", "2018–2026", kWh: 40, whPerMile: 268, chargeKW: 50),
        ev("nissan-ariya", "Nissan", "Ariya", "2023–2026", kWh: 87, whPerMile: 286, chargeKW: 130),
        ev("volkswagen-id4", "Volkswagen", "ID.4", "2021–2026", kWh: 77, whPerMile: 265, chargeKW: 170),
        ev("toyota-bz4x", "Toyota", "bZ4X", "2023–2026", kWh: 65, whPerMile: 258, chargeKW: 150),
        ev("subaru-solterra", "Subaru", "Solterra", "2023–2026", kWh: 65, whPerMile: 285, chargeKW: 100),
        ev("honda-prologue", "Honda", "Prologue", "2024–2026", kWh: 85, whPerMile: 287, chargeKW: 150),
        ev("bmw-i4", "BMW", "i4", "2022–2026", kWh: 81.5, whPerMile: 271, chargeKW: 200),

        // Plug-in hybrid: electric side (kWh / Wh/mi / AC kW) and fuel side.
        phev("toyota-rav4-prime", "Toyota", "RAV4 Prime", "2021–2026", kWh: 14.5, whPerMile: 345, tank: 14.5, mpg: 38, chargeKW: 6.6),
        phev("jeep-wrangler-4xe", "Jeep", "Wrangler 4xe", "2021–2026", kWh: 15, whPerMile: 700, tank: 17.2, mpg: 20, chargeKW: 7.2),
        phev("chrysler-pacifica-hybrid", "Chrysler", "Pacifica Hybrid", "2017–2026", kWh: 13, whPerMile: 406, tank: 16.5, mpg: 30, chargeKW: 6.6),
        phev("ford-escape-phev", "Ford", "Escape Plug-In Hybrid", "2020–2026", kWh: 11.2, whPerMile: 303, tank: 14.2, mpg: 37, chargeKW: 3.3),
        phev("hyundai-tucson-phev", "Hyundai", "Tucson Plug-In Hybrid", "2022–2026", kWh: 11.1, whPerMile: 336, tank: 11.1, mpg: 35, chargeKW: 7.2),
        phev("kia-niro-phev", "Kia", "Niro Plug-In Hybrid", "2023–2026", kWh: 9.8, whPerMile: 297, tank: 11.1, mpg: 48, chargeKW: 3.3),

        // Hybrid
        fuel("toyota-prius", "Toyota", "Prius", "2023–2026", powertrain: .hybrid, tank: 11.3, mpg: 57),
        fuel("toyota-camry-hybrid", "Toyota", "Camry", "2025–2026", powertrain: .hybrid, tank: 13.2, mpg: 51),
        fuel("honda-crv-hybrid", "Honda", "CR-V Hybrid", "2023–2026", powertrain: .hybrid, tank: 14, mpg: 40),
        fuel("ford-maverick-hybrid", "Ford", "Maverick Hybrid", "2022–2026", powertrain: .hybrid, tank: 13.8, mpg: 37),
        fuel("hyundai-elantra-hybrid", "Hyundai", "Elantra Hybrid", "2021–2026", powertrain: .hybrid, tank: 11, mpg: 54),

        // Gasoline
        fuel("ram-1500", "Ram", "1500", "2019–2026", powertrain: .gasoline, tank: 26, mpg: 20, profile: .ram1500_2026),
        fuel("ford-f150", "Ford", "F-150", "2021–2026", powertrain: .gasoline, tank: 23, mpg: 20),
        fuel("toyota-rav4", "Toyota", "RAV4", "2019–2026", powertrain: .gasoline, tank: 14.5, mpg: 30),
        fuel("honda-civic", "Honda", "Civic", "2022–2026", powertrain: .gasoline, tank: 12.4, mpg: 36),
        fuel("chevrolet-malibu", "Chevrolet", "Malibu", "2016–2025", powertrain: .gasoline, tank: 15.8, mpg: 33),
        fuel("subaru-outback", "Subaru", "Outback", "2020–2026", powertrain: .gasoline, tank: 18.5, mpg: 29),
        fuel("mazda-cx5", "Mazda", "CX-5", "2017–2026", powertrain: .gasoline, tank: 15.3, mpg: 28),
        fuel("jeep-wrangler", "Jeep", "Wrangler", "2018–2026", powertrain: .gasoline, tank: 21.5, mpg: 20),
    ]
}
