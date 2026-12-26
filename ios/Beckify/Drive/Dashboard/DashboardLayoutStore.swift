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

    /// Share the Bolt's charge with House Explorer. Only matters in a build with a key.
    @Published var sharesChargeLevel = true {
        didSet { defaults?.set(sharesChargeLevel, forKey: Key.sharesChargeLevel) }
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
        static let sharesChargeLevel = "beckify.drive.sharesChargeLevel"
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
        sharesChargeLevel = defaults.object(forKey: Key.sharesChargeLevel) as? Bool ?? true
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
