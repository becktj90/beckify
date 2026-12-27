import Foundation

/// "Will I make it?": what will be left in the battery or tank on arrival.
///
/// Uses the same consumption curve as `RouteEfficiency`, so the answer agrees
/// with the route's own estimate. Hills and wind are not included.
public enum TripCheck {
    public enum Answer: Equatable, Sendable {
        /// Arrives with the reserve intact even if the trip uses more than expected.
        case yes
        /// Expected to arrive, but not with much to spare.
        case tight
        case no
    }

    public struct Result: Equatable, Sendable {
        public let answer: Answer
        /// kWh or US gallons.
        public let neededAmount: Double
        /// Expected on arrival; below zero when it falls short.
        public let arrivalAmount: Double
        public let arrivalPercent: Double
        /// How much slower to drive for a yes. Nil when not needed, or when a
        /// reasonable amount would not be enough.
        public let slowerByKph: Double?
        let isElectric: Bool

        /// "You'll make it · 68% left".
        public func text(units: DriveUnitPreference) -> String {
            let left = isElectric ? String(format: "%.0f%% left", arrivalPercent)
                : units.speed == .mph ? String(format: "%.1f gal left", arrivalAmount)
                : String(format: "%.0f L left", arrivalAmount * 3.785411784)
            switch answer {
            case .yes: return "You'll make it · \(left)"
            case .tight: return "Tight · \(left)"
            case .no: return "Won't make it on this \(isElectric ? "charge" : "tank")"
            }
        }

        /// What would turn it into a yes, when slowing down is enough.
        public func advice(units: DriveUnitPreference) -> String? {
            slowerByKph.map {
                let slower = units.speed == .mph ? $0 / DriveUnitPreference.kmPerMile : $0
                return "About \(Int(slower.rounded(.up))) \(units.speed == .mph ? "mph" : "km/h") slower would leave a safe margin"
            }
        }
    }

    /// Kept in hand on arrival, percent of a full battery or tank.
    public static let reservePercent = 10.0
    /// How far real use may exceed the estimate and still be a yes. An
    /// assumption, chosen to cover hills, wind and a heavy foot.
    public static let caution = 0.15
    /// The most slowing down to suggest, and the average it is worth it above.
    static let mostSlowing = 0.2
    static let highwayKph = 75.0

    /// `fullAmount` is usable kWh or tank gallons, matching the economy.
    public static func check(
        percent: Double?, fullAmount: Double?, economy: RouteEfficiency.Economy,
        distanceMeters: Double, travelTime: TimeInterval
    ) -> Result? {
        guard let percent, (0...100).contains(percent), let full = positive(fullAmount),
              let distance = positive(distanceMeters), let time = positive(travelTime),
              let perMile = positive(economy.wattHoursPerMile).map({ $0 / 1_000 }) ?? positive(economy.milesPerGallon).map({ 1 / $0 })
        else { return nil }

        let have = percent / 100 * full
        func needed(kph: Double) -> Double {
            distance / 1_609.344 * perMile * RouteEfficiency.relativeUse(economy.shape, averageKph: kph)
        }
        func isComfortable(_ needed: Double) -> Bool {
            have - needed * (1 + caution) >= reservePercent / 100 * full
        }

        let kph = distance / time * 3.6
        let need = needed(kph: kph)
        let left = have - need
        let answer: Answer = isComfortable(need) ? .yes : left >= 0 ? .tight : .no
        var slower: Double?
        if answer != .yes, kph >= highwayKph {
            slower = stride(from: 1, through: kph * mostSlowing, by: 1).first { isComfortable(needed(kph: kph - $0)) }
        }
        return Result(answer: answer, neededAmount: need, arrivalAmount: left, arrivalPercent: left / full * 100, slowerByKph: slower,
                      isElectric: positive(economy.wattHoursPerMile) != nil)
    }

    private static func positive(_ value: Double?) -> Double? {
        value.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
    }
}
