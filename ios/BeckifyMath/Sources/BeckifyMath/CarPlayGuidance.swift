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

    public let rows: [Row]
    /// Speed and the readings the driver picked for the map.
    public let readings: [Reading]
    public let hasArrived: Bool
    public let isFindingRoute: Bool

    /// Shown from the moment the driver taps Go: a route can take seconds.
    public init(findingRouteTo destination: String) {
        rows = [Row("Finding your route", destination, symbol: "arrow.triangle.turn.up.right.diamond")]
        readings = []
        hasArrived = false
        isFindingRoute = true
    }

    public init(engine: NavigationEngine, isRerouting: Bool, destination: String, arrival: String, units: DriveUnitPreference, readings: [DriveCarPlayTile] = []) {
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

    /// The screen to show now, or nil to leave the last one up.
    public mutating func publish(_ screen: CarPlayGuidance, now: Date) -> CarPlayGuidance? {
        // Go and the route it finds are the driver's own action, not a refresh.
        let answersGo = screen.isFindingRoute || shown?.isFindingRoute == true
        guard screen != shown, answersGo || CarPlayPublishPolicy.shouldPublish(since: at, now: now) else { return nil }
        shown = screen
        at = now
        return screen
    }
}
