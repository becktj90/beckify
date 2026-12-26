/// Which car the app starts with: the one chosen before, or none. A new
/// install is asked; it is never given somebody else's car.
public enum VehicleSetup {
    /// Stands in until a car is chosen: standard readings, no planning figures.
    public static let unknownCar = VehicleProfile.generic

    /// Nil until the driver has chosen a car.
    public static func profile(stored: String?, selection: VehicleSelection?) -> VehicleProfile? {
        stored.flatMap(VehicleProfile.init(rawValue:)) ?? selection?.obdProfile
    }

    /// The chosen car, while the adapter is still set to the kind of car it
    /// is. Its figures must not follow onto a different one.
    public static func selection(_ selection: VehicleSelection?, drivenAs profile: VehicleProfile) -> VehicleSelection? {
        selection?.obdProfile == profile ? selection : nil
    }
}
