import BeckifyMath
import Foundation

/// The persisted vehicle choice (catalog entry or custom vehicle), shared
/// by every Drive surface. The store owns the choice; applying it means
/// selecting the matching OBD profile on the session, which the sheet
/// does at selection time. Planning reads the choice through
/// `planningDefaults(matching:)` so figures always belong to the car the
/// telemetry profile describes — if the driver picks a different profile
/// in the adapter sheet (for example the phone-only Tesla profile), the
/// catalog figures stop applying instead of leaking onto the wrong car.
final class VehicleSelectionStore: ObservableObject {
    static let shared = VehicleSelectionStore()

    @Published private(set) var selection: VehicleSelection?

    private let defaults: UserDefaults
    private static let key = "beckify.drive.vehicleSelection.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(VehicleSelection.self, from: data) {
            selection = decoded
        }
    }

    func select(_ selection: VehicleSelection?) {
        self.selection = selection
        if let selection, let data = try? JSONEncoder().encode(selection) {
            defaults.set(data, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }

    /// The selected vehicle's planning defaults, but only while the active
    /// OBD profile is the one that vehicle drives with.
    func planningDefaults(matching profile: VehicleProfile) -> DrivePlanning.Defaults? {
        guard let selection, selection.obdProfile == profile else { return nil }
        return selection.planningDefaults
    }
}
