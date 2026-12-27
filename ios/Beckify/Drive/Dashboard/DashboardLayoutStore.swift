import BeckifyMath
import Foundation

enum DriveAppearance: String, CaseIterable, Identifiable {
    case dark
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark: return "Dark"
        case .system: return "Match System"
        }
    }
}

/// Card order, hidden cards, units, and appearance. On-device UserDefaults only.
final class DashboardPreferences: ObservableObject {
    /// Shared by the Drive dashboard and the Map tab so a units or appearance
    /// change on one surface is visible on the other without a relaunch.
    static let shared = DashboardPreferences()

    @Published var layout: DashboardLayout {
        didSet { defaults?.set(layout.encoded(), forKey: Key.layout) }
    }
    /// Saved only once the user picks a unit, so the region keeps deciding until then.
    @Published var units: DriveUnitPreference {
        didSet {
            defaults?.set(units.speed.rawValue, forKey: Key.speed)
            defaults?.set(units.temperature.rawValue, forKey: Key.temperature)
            defaults?.set(units.power.rawValue, forKey: Key.power)
            defaults?.set(units.torque.rawValue, forKey: Key.torque)
        }
    }
    @Published var appearance: DriveAppearance {
        didSet { defaults?.set(appearance.rawValue, forKey: Key.appearance) }
    }

    /// A voice pack's id, or `NavVoiceLibrary.systemID`.
    @Published var navigationVoice: String = NavVoiceLibrary.defaultID {
        didSet { defaults?.set(navigationVoice, forKey: Key.navigationVoice) }
    }

    /// How much a recorded voice talks between directions.
    @Published var coDriver: CoDriver.Chattiness = .some {
        didSet { defaults?.set(coDriver.rawValue, forKey: Key.coDriver) }
    }

    /// The live readings over the phone's map.
    @Published var mapReadings = MapReadings() {
        didSet { defaults?.set(mapReadings.saved, forKey: Key.mapReadings) }
    }

    /// Prices as typed. Gallons and liters are kept apart so changing units
    /// never turns one into the other.
    @Published var electricityPrice = "" {
        didSet { defaults?.set(electricityPrice, forKey: Key.electricityPrice) }
    }
    @Published private var gallonPrice = "" {
        didSet { defaults?.set(gallonPrice, forKey: Key.gallonPrice) }
    }
    @Published private var literPrice = "" {
        didSet { defaults?.set(literPrice, forKey: Key.literPrice) }
    }

    func fuelPrice(units: DriveUnitPreference) -> String { units.speed == .mph ? gallonPrice : literPrice }

    /// For the settings field, in the units shown there.
    var fuelPrice: String {
        get { fuelPrice(units: units) }
        set { if units.speed == .mph { gallonPrice = newValue } else { literPrice = newValue } }
    }

    /// "$1.23", or nil without a price for what the car uses.
    func costText(_ insight: RouteEfficiency.Insight, units: DriveUnitPreference) -> String? {
        let prices = EnergyPrices(perKWh: EnergyPrices.parse(electricityPrice),
                                  perFuelUnit: EnergyPrices.parse(fuelPrice(units: units)))
        return insight.cost(prices, units: units)?
            .formatted(.currency(code: Locale.autoupdatingCurrent.currency?.identifier ?? "USD"))
    }

    private let defaults: UserDefaults?

    private enum Key {
        static let layout = "beckify.drive.dashboard.layout"
        static let speed = "beckify.drive.units.speed"
        static let temperature = "beckify.drive.units.temperature"
        static let power = "beckify.drive.units.power"
        static let torque = "beckify.drive.units.torque"
        static let appearance = "beckify.drive.appearance"
        static let navigationVoice = "beckify.drive.navigationVoice"
        static let coDriver = "beckify.drive.coDriver"
        static let mapReadings = "beckify.drive.mapReadings"
        static let electricityPrice = "beckify.drive.price.kWh"
        static let gallonPrice = "beckify.drive.price.gallon"
        static let literPrice = "beckify.drive.price.liter"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        layout = DashboardLayout.decoded(from: defaults.data(forKey: Key.layout))
        let system = DriveUnitPreference.region
        units = DriveUnitPreference(
            speed: defaults.string(forKey: Key.speed).flatMap(DriveSpeedUnit.init(rawValue:)) ?? system.speed,
            temperature: defaults.string(forKey: Key.temperature).flatMap(DriveTemperatureUnit.init(rawValue:)) ?? system.temperature,
            power: defaults.string(forKey: Key.power).flatMap(DrivePowerUnit.init(rawValue:)) ?? system.power,
            torque: defaults.string(forKey: Key.torque).flatMap(DriveTorqueUnit.init(rawValue:)) ?? system.torque
        )
        appearance = defaults.string(forKey: Key.appearance).flatMap(DriveAppearance.init(rawValue:)) ?? .dark
        navigationVoice = defaults.string(forKey: Key.navigationVoice) ?? NavVoiceLibrary.defaultID
        coDriver = defaults.string(forKey: Key.coDriver).flatMap(CoDriver.Chattiness.init(rawValue:)) ?? .some
        mapReadings = MapReadings(saved: defaults.string(forKey: Key.mapReadings))
        electricityPrice = defaults.string(forKey: Key.electricityPrice) ?? ""
        gallonPrice = defaults.string(forKey: Key.gallonPrice) ?? ""
        literPrice = defaults.string(forKey: Key.literPrice) ?? ""
    }

    /// In-memory preferences for previews.
    init(preview units: DriveUnitPreference, layout: DashboardLayout = .standard, appearance: DriveAppearance = .dark) {
        defaults = nil
        self.layout = layout
        self.units = units
        self.appearance = appearance
    }

    func useSystemUnits() {
        units = .region
        defaults?.removeObject(forKey: Key.speed)
        defaults?.removeObject(forKey: Key.temperature)
        defaults?.removeObject(forKey: Key.power)
        defaults?.removeObject(forKey: Key.torque)
    }

}

extension DriveUnitPreference {
    /// Units from the iPhone's region (Settings → General → Language & Region).
    /// CarPlay always uses these; the phone dashboard starts from them until
    /// the user picks units in its settings.
    static var region: DriveUnitPreference {
        let system = Locale.autoupdatingCurrent.measurementSystem
        let identifier = system == .us ? "us" : (system == .uk ? "uk" : "metric")
        return DriveUnitPreference.systemDefault(measurementSystem: identifier)
    }
}
