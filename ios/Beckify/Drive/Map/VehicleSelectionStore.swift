import BeckifyMath
import Foundation

/// The persisted vehicle choice (catalog entry or custom vehicle), shared
/// by every Drive surface. The store owns the choice; `DashboardModel.choose`
/// applies it, together with the matching OBD profile. Planning reads the choice through
/// `planningDefaults(matching:)` so figures always belong to the car the
/// telemetry profile describes — if the driver picks a different profile
/// in the adapter sheet (for example the phone-only Tesla profile), the
/// catalog figures stop applying instead of leaking onto the wrong car.
final class VehicleSelectionStore: ObservableObject {
    static let shared = VehicleSelectionStore()

    @Published private(set) var selection: VehicleSelection?
    /// Cars chosen before, newest first, so a household can switch in one tap.
    @Published private(set) var recents: [VehicleSelection] = []

    private let defaults: UserDefaults
    private static let key = "beckify.drive.vehicleSelection.v1"
    private static let recentsKey = "beckify.drive.vehicleRecents.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(VehicleSelection.self, from: data) {
            selection = decoded
        }
        if let data = defaults.data(forKey: Self.recentsKey),
           let decoded = try? JSONDecoder().decode([VehicleSelection].self, from: data) {
            recents = decoded
        }
    }

    func select(_ selection: VehicleSelection?) {
        // The car being left counts too: it may predate the recents list.
        for car in [self.selection, selection].compactMap({ $0 }) {
            recents = CarPlayVehiclePicker.recents(recents, adding: car)
        }
        if let data = try? JSONEncoder().encode(recents) {
            defaults.set(data, forKey: Self.recentsKey)
        }
        self.selection = selection
        if let selection, let data = try? JSONEncoder().encode(selection) {
            defaults.set(data, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }

    /// The selected vehicle, but only while the active OBD profile is the one
    /// that vehicle drives with.
    func selection(matching profile: VehicleProfile) -> VehicleSelection? {
        VehicleSetup.selection(selection, drivenAs: profile)
    }

    /// The selected vehicle's planning defaults, under the same rule.
    func planningDefaults(matching profile: VehicleProfile) -> DrivePlanning.Defaults? {
        selection(matching: profile)?.planningDefaults
    }

    /// The selected vehicle's full-tank range, under the same rule.
    func fuelRangeMiles(matching profile: VehicleProfile) -> Double? {
        selection(matching: profile)?.fuelRangeMiles
    }
}
