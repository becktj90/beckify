import Foundation

/// Fuel left, fuel used and economy for a car with a tank, in the region's
/// units: US gallons with miles, liters with kilometers. All rest on the chosen
/// car's published tank size and mpg, so each is nil without them.
enum FuelFigures {
    static let litersPerGallon = 3.785411784

    /// "13.0 gal": the share of the tank the car reports.
    static func left(_ input: DriveCarPlayTileInputs, _ units: DriveUnitPreference) -> String? {
        left(percent: input.fuelPercent, tankGallons: input.tankGallons, units: units)
    }

    static func left(percent: Double?, tankGallons: Double?, units: DriveUnitPreference) -> String? {
        guard let percent, (0...100).contains(percent), let tank = positive(tankGallons) else { return nil }
        return volume(percent / 100 * tank, units, decimals: 1)
    }

    /// "1.00 gal": the trip's distance at the published economy.
    static func used(_ input: DriveCarPlayTileInputs, _ units: DriveUnitPreference) -> String? {
        guard let mpg = positive(input.milesPerGallon), let km = positive(input.tripKm) else { return nil }
        return volume(km / DriveUnitPreference.kmPerMile / mpg, units, decimals: 2)
    }

    static func economy(_ input: DriveCarPlayTileInputs, _ units: DriveUnitPreference) -> String? {
        guard let mpg = positive(input.milesPerGallon) else { return nil }
        return units.speed == .mph
            ? String(format: "%.0f mpg", mpg)
            : String(format: "%.1f L/100 km", 100 * litersPerGallon / (mpg * DriveUnitPreference.kmPerMile))
    }

    private static func volume(_ gallons: Double, _ units: DriveUnitPreference, decimals: Int) -> String {
        units.speed == .mph
            ? String(format: "%.\(decimals)f gal", gallons)
            : String(format: "%.\(decimals)f L", gallons * litersPerGallon)
    }

    private static func positive(_ value: Double?) -> Double? {
        value.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
    }
}

extension DrivePlanning {
    /// "13.0 gal" left in the tank, for the phone's fuel card.
    public static func fuelLeftText(fuelPercent: Double?, tankGallons: Double?, units: DriveUnitPreference) -> String? {
        FuelFigures.left(percent: fuelPercent, tankGallons: tankGallons, units: units)
    }
}
