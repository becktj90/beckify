/// Which car the app starts with: the one chosen before, or none. A new
/// install is asked; it is never given somebody else's car.
public enum VehicleSetup {
    /// Stands in until a car is chosen: standard readings, no planning figures.
    public static let unknownCar = VehicleProfile.generic

    /// Nil until the driver has chosen a car.
    public static func profile(stored: String?, selection: VehicleSelection?) -> VehicleProfile? {
        stored.flatMap(VehicleProfile.init(rawValue:)) ?? selection?.obdProfile
    }
}
