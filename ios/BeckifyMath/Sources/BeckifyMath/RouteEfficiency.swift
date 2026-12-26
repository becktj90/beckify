import Foundation

/// Which of MapKit's routes uses the least energy or fuel in *this* car.
///
/// MapKit gives each route's length and its travel time in current traffic.
/// Their ratio, the average speed, says a lot about consumption: a low average
/// means stops and idling, a high one means drag. Each curve below turns it
/// into consumption relative to the car's combined figure.
///
/// Everything here is an estimate. Hills are not included: MapKit does not
/// report them.
public enum RouteEfficiency {
    /// How consumption changes with average speed.
    public enum Shape: Equatable, Sendable {
        /// Recovers energy when slowing, so stop-and-go costs little. Also
        /// used for hybrids, whose EPA city and highway figures are close.
        case electric
        /// Burns fuel idling and gets nothing back from braking.
        case engine

        /// Consumption = base + drag × v² + idle ÷ v, with v in km/h. Solved
        /// through three points of (average speed, relative consumption):
        /// EPA city at 31.5 km/h, EPA highway at 78, and an assumed 110 km/h
        /// freeway. The ratios are typical ones, not one model's figures:
        /// electric 0.93, 1.02, 1.25; engine 1.20, 0.85, 1.00.
        var curve: (base: Double, drag: Double, idle: Double) {
            switch self {
            case .electric: return (0.6773, 4.2347e-5, 6.637)
            case .engine: return (0.1965, 4.368e-5, 30.24)
            }
        }
    }

    public struct Economy: Equatable, Sendable {
        public let shape: Shape
        public let wattHoursPerMile: Double?
        public let milesPerGallon: Double?

        public init(shape: Shape, wattHoursPerMile: Double? = nil, milesPerGallon: Double? = nil) {
            self.shape = shape
            self.wattHoursPerMile = wattHoursPerMile
            self.milesPerGallon = milesPerGallon
        }

        /// For weather: −0.2 is 20% less range. The temperature figures are for
        /// electric cars, so an mpg is left alone.
        public func adjusted(rangeChange: Double?) -> Economy {
            guard let rangeChange, rangeChange.isFinite, rangeChange > -1, let wattHoursPerMile else { return self }
            return Economy(shape: shape, wattHoursPerMile: wattHoursPerMile / (1 + rangeChange), milesPerGallon: milesPerGallon)
        }
    }

    /// What the car has: percent of a full battery (kWh) or tank (gallons).
    public struct Supply: Equatable, Sendable {
        public let percent: Double
        public let fullAmount: Double

        public init(percent: Double, fullAmount: Double) {
            self.percent = percent
            self.fullAmount = fullAmount
        }
    }

    public struct Route: Equatable, Sendable {
        public let id: Int
        public let distanceMeters: Double
        public let travelTime: TimeInterval

        public init(id: Int, distanceMeters: Double, travelTime: TimeInterval) {
            self.id = id
            self.distanceMeters = distanceMeters
            self.travelTime = travelTime
        }
    }

    public struct Insight: Equatable, Sendable, Identifiable {
        public let id: Int
        public let isFastest: Bool
        public let isMostEfficient: Bool
        /// kWh or US gallons; nil when the car's figures are unknown.
        public let amount: Double?
        let unit: String
        /// Nil without a reading of the battery or fuel level.
        public let check: TripCheck.Result?

        public var useText: String? {
            amount.map { String(format: unit == "gal" ? "%.2f %@ est." : "%.1f %@ est.", $0, unit) }
        }
    }

    /// With no amounts to show, routes this close are a tie.
    static let tieFraction = 0.01

    public static func relativeUse(_ shape: Shape, averageKph: Double) -> Double {
        let speed = min(max(averageKph, 10), 130)
        let curve = shape.curve
        return curve.base + curve.drag * speed * speed + curve.idle / speed
    }

    /// One insight per route, in the order given. Labels need a rival, and
    /// "most efficient" needs a car: electric and engine cars can disagree.
    public static func compare(_ routes: [Route], economy: Economy?, supply: Supply?) -> [Insight] {
        guard let economy else {
            let fastest = routes.min { $0.travelTime < $1.travelTime }?.id
            return routes.map {
                Insight(id: $0.id, isFastest: routes.count > 1 && $0.id == fastest, isMostEfficient: false,
                        amount: nil, unit: "", check: nil)
            }
        }
        let costs = routes.map { route -> Double in
            let kph = route.travelTime > 0 ? route.distanceMeters / route.travelTime * 3.6 : 0
            return route.distanceMeters / 1_609.344 * relativeUse(economy.shape, averageKph: kph)
        }
        let fastest = routes.min { $0.travelTime < $1.travelTime }?.id
        // Compare the amounts as displayed, so the label always agrees with
        // the numbers beside it. Equal ones go to the faster route.
        let perMile = economy.wattHoursPerMile.map { ($0 / 1_000, 10.0) }
            ?? economy.milesPerGallon.flatMap { $0 > 0 ? (1 / $0, 100.0) : nil }
        let ranked = costs.map { cost in perMile.map { (cost * $0.0 * $0.1).rounded() } ?? cost }
        let least = ranked.min() ?? 0
        let margin = perMile == nil ? least * tieFraction : 0
        let efficient = zip(routes, ranked).filter { $0.1 <= least + margin }
            .min { $0.0.travelTime < $1.0.travelTime }?.0.id
        return zip(routes, costs).map { route, cost in
            let kWh = economy.wattHoursPerMile.map { cost * $0 / 1_000 }
            let gallons = economy.milesPerGallon.flatMap { $0 > 0 ? cost / $0 : nil }
            return Insight(
                id: route.id,
                isFastest: routes.count > 1 && route.id == fastest,
                isMostEfficient: routes.count > 1 && route.id == efficient,
                amount: kWh ?? gallons,
                unit: kWh == nil ? "gal" : "kWh",
                check: TripCheck.check(
                    percent: supply?.percent, fullAmount: supply?.fullAmount, economy: economy,
                    distanceMeters: route.distanceMeters, travelTime: route.travelTime
                )
            )
        }
    }

    /// The figures for the car being driven. `wattHoursPerMile` is the one the
    /// dashboard already uses: typed, measured this trip, or published.
    public static func economy(for selection: VehicleSelection?, wattHoursPerMile: Double?, layout: DriveLayout) -> Economy {
        switch selection?.powertrain {
        case .gasoline: return Economy(shape: .engine, milesPerGallon: selection?.mpgCombined)
        case .hybrid: return Economy(shape: .electric, milesPerGallon: selection?.mpgCombined)
        // It may drive on either, so an amount would be a guess.
        case .plugInHybrid: return Economy(shape: .electric)
        case .ev: return Economy(shape: .electric, wattHoursPerMile: wattHoursPerMile)
        case nil:
            return layout == .powertrain ? Economy(shape: .engine) : Economy(shape: .electric, wattHoursPerMile: wattHoursPerMile)
        }
    }

    /// The point where a route is farthest from the others, so Apple Maps can
    /// be asked to go through it. Nil when it never leaves them by much.
    public static func viaPoint(of route: [NavCoordinate], others: [[NavCoordinate]]) -> NavCoordinate? {
        let rivals = others.map { thinned($0, to: 1_000) }.filter { $0.count > 1 }
            .map { (points: $0, cumulative: NavGeometry.cumulativeLengths(of: $0)) }
        guard !rivals.isEmpty else { return nil }
        let candidates = thinned(route, to: 120).map { point -> (NavCoordinate, Double) in
            let gaps = rivals.compactMap {
                NavGeometry.project(point, onto: $0.points, cumulative: $0.cumulative)?.crossTrackMeters
            }
            return (point, gaps.min() ?? 0)
        }
        guard let best = candidates.max(by: { $0.1 < $1.1 }), best.1 > 200 else { return nil }
        return best.0
    }

    private static func thinned(_ points: [NavCoordinate], to limit: Int) -> [NavCoordinate] {
        guard points.count > limit else { return points }
        let step = Double(points.count - 1) / Double(limit - 1)
        return (0..<limit).map { points[Int((Double($0) * step).rounded())] }
    }
}
