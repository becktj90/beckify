import Foundation

/// What the CarPlay Directions tab shows while Beckify guides a trip.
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

    public let rows: [Row]
    public let hasArrived: Bool
    /// Changes when something happens (a new turn, a distance band, leaving
    /// the route, arriving), and not as the distance simply counts down.
    let event: String

    public init(engine: NavigationEngine, isRerouting: Bool, destination: String, arrival: String, units: DriveUnitPreference) {
        hasArrived = engine.phase == .arrived
        if engine.phase == .arrived {
            rows = [Row("You've arrived", destination, symbol: "flag.checkered")]
            event = "arrived"
            return
        }
        let trip = Row(
            String(format: "%.1f ", units.distance(fromKilometers: engine.distanceRemainingMeters / 1_000)) + "\(units.distanceLabel), arrive \(arrival)",
            destination, symbol: "mappin.and.ellipse"
        )
        if isRerouting || engine.phase == .offRoute {
            rows = [Row("Finding a new route", "You left the route", symbol: "arrow.triangle.2.circlepath"), trip]
            event = "offRoute"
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
        let band = ([NavigationEngine.maneuverLeadMeters] + NavigationEngine.announceBandsMeters).first { (away ?? .infinity) <= $0 }
        event = "\(engine.currentStepIndex)-\(band.map { "\($0)" } ?? "far")"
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

/// Apple lets a driving-task app refresh its figures on a schedule no more
/// than every 10 seconds. The countdown keeps to that. A new turn, crossing a
/// distance band, leaving the route and arriving are single events, so those
/// show at once: ten seconds is a quarter mile on the highway.
public struct CarPlayGuidanceClock {
    private var shown: CarPlayGuidance?
    private var at: Date?

    public init() {}

    /// The screen to show now, or nil to leave the last one up.
    public mutating func publish(_ screen: CarPlayGuidance, now: Date) -> CarPlayGuidance? {
        guard screen != shown else { return nil }
        guard screen.event != shown?.event || CarPlayPublishPolicy.shouldPublish(since: at, now: now) else { return nil }
        shown = screen
        at = now
        return screen
    }
}
