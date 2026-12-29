import Foundation

/// What the driver pays, typed in once. Nothing is looked up.
public struct EnergyPrices: Equatable, Sendable {
    public let perKWh: Double?
    /// Per gallon or per liter, whichever the driver's units use.
    public let perFuelUnit: Double?

    public init(perKWh: Double?, perFuelUnit: Double?) {
        self.perKWh = perKWh
        self.perFuelUnit = perFuelUnit
    }

    /// Takes a decimal comma. The ceiling only keeps nonsense out of the sums:
    /// some currencies have prices in the tens of thousands.
    public static func parse(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        return Double(cleaned).flatMap { $0 > 0 && $0 <= 1_000_000 ? $0 : nil }
    }
}

extension RouteEfficiency.Insight {
    private var isFuel: Bool { unit == "gal" }

    /// Nil without a price for what this car uses, or an amount to price.
    public func cost(_ prices: EnergyPrices, units: DriveUnitPreference) -> Double? {
        guard let amount else { return nil }
        if !isFuel { return prices.perKWh.map { $0 * amount } }
        let sold = units.speed == .mph ? amount : amount * FuelFigures.litersPerGallon
        return prices.perFuelUnit.map { $0 * sold }
    }

    public func useText(units: DriveUnitPreference) -> String? {
        amount.map { amount in
            // A short remaining leg can still use energy even when it
            // rounds to zero at the precision of a route comparison.
            if !isFuel {
                return amount > 0 && amount < 0.05 ? "<0.1 kWh est." : String(format: "%.1f kWh est.", amount)
            }
            if units.speed == .mph {
                return amount > 0 && amount < 0.005 ? "<0.01 gal est." : String(format: "%.2f gal est.", amount)
            }
            let liters = amount * FuelFigures.litersPerGallon
            return liters > 0 && liters < 0.05 ? "<0.1 L est." : String(format: "%.1f L est.", liters)
        }
    }
}
