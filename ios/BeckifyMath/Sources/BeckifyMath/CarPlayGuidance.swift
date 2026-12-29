import Foundation

/// What the CarPlay Turns tab shows while Beckify guides a trip.
///
/// Apple's maneuver cards and its moving map belong to apps with the CarPlay
/// navigation permission. A driving-task app may show a list, so this is the
/// same information as rows: the next turn, the one after, the road, the trip.
public struct CarPlayGuidance: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        public let title: String
        public let detail: String
        public let symbol: String

        init(_ title: String, _ detail: String = "", symbol: String) {
            self.title = title
            self.detail = detail
            self.symbol = symbol
        }
    }

    /// One live reading: "72%" over "Charge".
    public struct Reading: Equatable, Sendable {
        public let kind: DriveCarPlayTile.Kind
        public let value: String
        public let name: String
        public let symbol: String

        public init(_ tile: DriveCarPlayTile) {
            kind = tile.kind
            // The word goes first, where a long name can't cut it off.
            name = tile.isEstimate ? "Est. " + tile.title : tile.title
            symbol = tile.symbol
            let attached = tile.unit == "%" || tile.unit.hasPrefix("°")
            value = tile.unit.isEmpty || tile.value == DriveCarPlayTiles.missing ? tile.value : tile.value + (attached ? "" : " ") + tile.unit
        }
    }

    /// Reserve space for the way out before filling the list with optional data.
    public enum Item: Equatable, Sendable {
        case information(Row), gauges, voice, appleMaps, end, cancel, done
    }

    public func items(limit: Int, canOpenMaps: Bool) -> [Item] {
        guard limit > 0 else { return [] }
        let exit: Item = hasArrived ? .done : isFindingRoute ? .cancel : .end
        guard limit > 1 else { return [exit] }
        var items: [Item] = [.information(rows[0])]
        if hasArrived || isFindingRoute { return items + [exit] }
        let budget = limit - 1
        if !readings.isEmpty && items.count < budget { items.append(.gauges) }
        if let outlook, items.count < budget { items.append(.information(outlook)) }
        // Keep the trip summary ahead of secondary turns when space runs out.
        let extra = rows.dropFirst()
        if let trip = extra.last, items.count < budget {
            items += extra.dropLast().prefix(budget - items.count - 1).map(Item.information)
            items.append(.information(trip))
        }
        if items.count < budget { items.append(.voice) }
        items.append(exit)
        if canOpenMaps && items.count < limit { items.append(.appleMaps) }
        return items
    }

    /// Use the remaining leg, the car's adjusted economy and the driver's own
    /// prices. A level sensor is optional. Never guess the reserve without it.
    public static func remainingTrip(
        engine: NavigationEngine, economy: RouteEfficiency.Economy?, supply: RouteEfficiency.Supply?,
        units: DriveUnitPreference, costText: (RouteEfficiency.Insight) -> String?
    ) -> Row? {
        guard engine.phase == .enRoute, let economy,
              engine.distanceRemainingMeters > 0, engine.estimatedTimeRemaining > 0 else { return nil }
        let leg = RouteEfficiency.Route(id: 0, distanceMeters: engine.distanceRemainingMeters,
                                        travelTime: engine.estimatedTimeRemaining)
        guard let insight = RouteEfficiency.compare([leg], economy: economy, supply: supply).first,
              let amount = insight.amount, amount.isFinite, amount > 0,
              let use = insight.useText(units: units) else { return nil }
        let electric = economy.wattHoursPerMile != nil
        let detail = [use, costText(insight)].compactMap { $0 }.joined(separator: " · ")
        let symbol = electric ? "bolt.fill" : "fuelpump.fill"
        guard let check = insight.check else {
            return Row(electric ? "Energy to destination" : "Fuel to destination", detail, symbol: symbol)
        }
        if check.answer == .no {
            return Row(electric ? "Charge may fall short" : "Fuel may fall short", detail, symbol: "exclamationmark.triangle.fill")
        }
        let left = electric ? String(format: "%.0f%%", check.arrivalPercent)
            : units.speed == .mph ? String(format: "%.1f gal", check.arrivalAmount)
            : String(format: "%.1f L", check.arrivalAmount * FuelFigures.litersPerGallon)
        let tight = check.answer == .tight
        return Row((tight ? "Tight · " : "") + "Est. \(left) on arrival", detail,
                   symbol: tight ? "exclamationmark.triangle.fill" : symbol)
    }

    public let outlook: Row?
    public let rows: [Row]
    /// Speed and the readings the driver picked for the map.
    public let readings: [Reading]
    public let hasArrived: Bool
    public let isFindingRoute: Bool

    /// Shown from the moment the driver taps Go: a route can take seconds.
    public init(findingRouteTo destination: String) {
        rows = [Row("Finding your route", destination, symbol: "arrow.triangle.turn.up.right.diamond")]
        outlook = nil
        readings = []
        hasArrived = false
        isFindingRoute = true
    }

    public init(engine: NavigationEngine, isRerouting: Bool, destination: String, arrival: String, units: DriveUnitPreference, readings: [DriveCarPlayTile] = [], outlook: Row? = nil) {
        self.outlook = engine.phase == .enRoute && !isRerouting ? outlook : nil
        self.readings = readings.map(Reading.init)
        isFindingRoute = false
        hasArrived = engine.phase == .arrived
        if engine.phase == .arrived {
            rows = [Row("You've arrived", destination, symbol: "flag.checkered")]
            return
        }
        let trip = Row(
            String(format: "%.1f ", units.distance(fromKilometers: engine.distanceRemainingMeters / 1_000)) + "\(units.distanceLabel), arrive \(arrival)",
            destination, symbol: "mappin.and.ellipse"
        )
        if isRerouting || engine.phase == .offRoute {
            rows = [Row("Finding a new route", "You left the route", symbol: "arrow.triangle.2.circlepath"), trip]
            return
        }
        var rows: [Row] = []
        let away = engine.distanceToNextManeuverMeters
        if let step = engine.nextStep, let away {
            rows.append(Row(Self.distance(away, units: units), step.instructions, symbol: (engine.nextManeuver ?? .straight).symbolName))
            if let next = engine.nextStepIndex, engine.route.steps.indices.contains(next + 1) {
                let after = engine.route.steps[next + 1]
                let maneuver = engine.maneuver(at: next + 1) ?? .straight
                rows.append(maneuver == .arrive
                    ? Row("Then arrive", Self.distance(step.distanceMeters, units: units) + " later", symbol: maneuver.symbolName)
                    : Row("Then " + Self.distance(step.distanceMeters, units: units) + " later", after.instructions, symbol: maneuver.symbolName))
            }
        }
        if let road = engine.currentStep.flatMap({ Self.road(in: $0.instructions) }) {
            rows.append(Row("On \(road)", symbol: "road.lanes"))
        }
        self.rows = rows + [trip]
    }

    /// Rounded to what a driver can use. Never "0 ft".
    static func distance(_ meters: Double, units: DriveUnitPreference) -> String {
        if meters <= NavigationEngine.maneuverLeadMeters { return "Now" }
        switch units.speed {
        case .mph:
            let feet = meters / 0.3048
            return feet < 1_500 ? "\(Int((feet / 50).rounded()) * 50) ft" : String(format: "%.1f mi", meters / 1_609.344)
        case .kmh:
            return meters < 975 ? "\(Int((meters / 50).rounded()) * 50) m" : String(format: "%.1f km", meters / 1_000)
        }
    }

    /// The road an English instruction puts you on. Nil when it names none.
    static func road(in instruction: String) -> String? {
        for lead in [" onto ", " on "] {
            guard let found = instruction.range(of: lead) else { continue }
            var name = instruction[found.upperBound...]
            for end in [" toward ", " towards "] {
                if let cut = name.range(of: end) { name = name[..<cut.lowerBound] }
            }
            return name.isEmpty ? nil : String(name)
        }
        return nil
    }
}

/// Holds the Turns tab to the cadence every other CarPlay screen keeps:
/// Apple allows a driving-task app one refresh every 10 seconds. The voice is
/// what calls a turn on time; this can trail it by up to that long.
public struct CarPlayGuidanceClock {
    private var shown: CarPlayGuidance?
    private var at: Date?

    public init() {}

    /// When a screen held back now may show. Nil when nothing is held to the
    /// cadence, so the screen's own timer is soon enough.
    public func nextCheck(now: Date) -> Date? {
        guard let due = at?.addingTimeInterval(CarPlayPublishPolicy.minimumInterval), due > now else { return nil }
        return due
    }

    /// Skip formatting all the readings on every GPS callback while the
    /// screen is rate limited. A tap on Go and its result bypass the wait.
    public func shouldPrepare(findingRoute: Bool, now: Date) -> Bool {
        findingRoute || shown?.isFindingRoute == true || CarPlayPublishPolicy.shouldPublish(since: at, now: now)
    }

    /// The screen to show now, or nil to leave the last one up.
    public mutating func publish(_ screen: CarPlayGuidance, now: Date) -> CarPlayGuidance? {
        // Go and the route it finds are the driver's own action, not a refresh.
        guard screen != shown, shouldPrepare(findingRoute: screen.isFindingRoute, now: now) else { return nil }
        shown = screen
        at = now
        return screen
    }
}
