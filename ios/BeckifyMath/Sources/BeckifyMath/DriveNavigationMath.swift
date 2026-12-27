import Foundation

/// Pure navigation math for Beckify Map: route geometry and the guidance
/// state machine. MapKit stays in the app target; everything here is plain
/// coordinates and distances, so the maneuver logic is unit-tested without a
/// map, a GPS, or a simulator.
///
/// Model: a route is a polyline plus steps in the engine's convention —
/// step *i*'s instruction is the maneuver at the step's start point, and its
/// `distanceMeters` is the distance to travel after that maneuver to reach
/// the next one. MKDirections uses the opposite convention (the instruction
/// is performed at the *end* of the step), so its steps must go through
/// `NavRoutePlan(points:mapKitLegs:expectedTravelTime:)`. The engine projects each fix onto the polyline, works in
/// polyline-distance space (step boundaries are scaled onto it, so a small
/// disagreement between the step distances and the drawn line cannot skew
/// the maneuvers), and emits prompts as events the app speaks and shows.

// MARK: - Geometry

/// A latitude/longitude pair, degrees.
public struct NavCoordinate: Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

public enum NavGeometry {
    /// Mean Earth radius, meters.
    public static let earthRadiusMeters = 6_371_000.0

    /// Great-circle distance between two coordinates, meters.
    public static func distanceMeters(from a: NavCoordinate, to b: NavCoordinate) -> Double {
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let dLat = (b.latitude - a.latitude) * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadiusMeters * asin(min(1, h.squareRoot()))
    }

    /// Cumulative distance at each polyline vertex, starting at 0.
    public static func cumulativeLengths(of points: [NavCoordinate]) -> [Double] {
        guard points.count > 1 else { return points.isEmpty ? [] : [0] }
        var lengths = [0.0]
        for index in 1..<points.count {
            lengths.append(lengths[index - 1] + distanceMeters(from: points[index - 1], to: points[index]))
        }
        return lengths
    }

    /// Where a fix falls on a route: how far along it the nearest point sits,
    /// and how far off the line the fix is. Local tangent-plane projection
    /// per segment — accurate to well under a meter at route scale.
    public struct Projection: Equatable, Sendable {
        public var distanceAlongMeters: Double
        public var crossTrackMeters: Double
        public var segmentIndex: Int
    }

    /// Shortest signed longitude difference, degrees, in (−180, 180].
    /// Needed so a segment that crosses ±180° is a short hop, matching
    /// `distanceMeters` / `cumulativeLengths`.
    public static func longitudeDeltaDegrees(from: Double, to: Double) -> Double {
        var delta = (to - from).truncatingRemainder(dividingBy: 360)
        if delta > 180 { delta -= 360 }
        if delta <= -180 { delta += 360 }
        return delta
    }

    /// Projects `point` onto the polyline. When `preferredDistanceAlong` is
    /// set, equally close overlapping segments (out-and-back, retraced roads)
    /// resolve to the candidate nearest that prior progress so the return
    /// leg cannot snap back to the outbound start.
    public static func project(
        _ point: NavCoordinate,
        onto points: [NavCoordinate],
        cumulative: [Double],
        preferredDistanceAlong: Double? = nil
    ) -> Projection? {
        guard points.count > 1, cumulative.count == points.count else { return nil }
        var candidates: [Projection] = []
        candidates.reserveCapacity(points.count - 1)
        for index in 0..<(points.count - 1) {
            var candidate = project(point, ontoSegmentFrom: points[index], to: points[index + 1], base: cumulative[index])
            candidate.segmentIndex = index
            candidates.append(candidate)
        }
        guard let nearestCross = candidates.map(\.crossTrackMeters).min() else { return nil }
        // GPS noise can make two overlapping segments look equally close.
        let close = candidates.filter { $0.crossTrackMeters <= nearestCross + 8 }
        if let preferred = preferredDistanceAlong {
            return close.min { lhs, rhs in
                let leftDelta = abs(lhs.distanceAlongMeters - preferred)
                let rightDelta = abs(rhs.distanceAlongMeters - preferred)
                if abs(leftDelta - rightDelta) > 0.5 { return leftDelta < rightDelta }
                let leftBehind = lhs.distanceAlongMeters + 1 < preferred
                let rightBehind = rhs.distanceAlongMeters + 1 < preferred
                if leftBehind != rightBehind { return !leftBehind }
                return lhs.segmentIndex < rhs.segmentIndex
            }
        }
        return close.min { lhs, rhs in
            if abs(lhs.crossTrackMeters - rhs.crossTrackMeters) > 0.01 {
                return lhs.crossTrackMeters < rhs.crossTrackMeters
            }
            return lhs.segmentIndex < rhs.segmentIndex
        }
    }

    private static func project(_ point: NavCoordinate, ontoSegmentFrom a: NavCoordinate, to b: NavCoordinate, base: Double) -> Projection {
        // Tangent plane at the fix: x east, y north, meters.
        // Longitude deltas are unwrapped so a ±180° crossing stays local.
        let metersPerDegreeLat = earthRadiusMeters * .pi / 180
        let metersPerDegreeLon = metersPerDegreeLat * cos(point.latitude * .pi / 180)
        let ax = longitudeDeltaDegrees(from: point.longitude, to: a.longitude) * metersPerDegreeLon
        let ay = (a.latitude - point.latitude) * metersPerDegreeLat
        let bx = longitudeDeltaDegrees(from: point.longitude, to: b.longitude) * metersPerDegreeLon
        let by = (b.latitude - point.latitude) * metersPerDegreeLat
        let dx = bx - ax
        let dy = by - ay
        let lengthSquared = dx * dx + dy * dy
        // The fix is the plane's origin; t is the fraction along A→B of the
        // point nearest the fix.
        let t = lengthSquared > 0 ? min(1, max(0, -(ax * dx + ay * dy) / lengthSquared)) : 0
        let nearX = ax + t * dx
        let nearY = ay + t * dy
        let segmentLength = lengthSquared.squareRoot()
        return Projection(
            distanceAlongMeters: base + t * segmentLength,
            crossTrackMeters: (nearX * nearX + nearY * nearY).squareRoot(),
            segmentIndex: 0
        )
    }
}

// MARK: - Route plan

/// One maneuver step: the instruction is performed at the step's start;
/// `distanceMeters` is then traveled to reach the next step's start.
public struct NavRouteStep: Equatable, Sendable {
    public var instructions: String
    public var distanceMeters: Double

    public init(instructions: String, distanceMeters: Double) {
        self.instructions = instructions
        self.distanceMeters = distanceMeters
    }
}

/// A route as the engine consumes it.
public struct NavRoutePlan: Equatable, Sendable {
    public var points: [NavCoordinate]
    public var steps: [NavRouteStep]
    public var expectedTravelTime: TimeInterval

    public init(points: [NavCoordinate], steps: [NavRouteStep], expectedTravelTime: TimeInterval) {
        self.points = points
        self.steps = steps
        self.expectedTravelTime = expectedTravelTime
    }
}

extension NavRoutePlan {
    /// Build a plan from `MKRoute.steps`, in order.
    ///
    /// An `MKRoute.Step` covers the drive *up to* its maneuver: its polyline
    /// and distance end where the instruction is performed. Measured on real
    /// routes (12 of 12 "Turn left/right" steps bend at the step's end; the
    /// first step is always an empty instruction of zero length). Feeding
    /// those steps to the engine unshifted announced every turn one maneuver
    /// early. Here each instruction moves to the start of the step after it.
    /// The leading step is the drive to the first maneuver, with no
    /// instruction; the last is the arrival, with zero distance.
    public init(points: [NavCoordinate], mapKitLegs: [NavRouteStep], expectedTravelTime: TimeInterval) {
        var steps: [NavRouteStep] = mapKitLegs.isEmpty ? [] : [NavRouteStep(instructions: "", distanceMeters: 0)]
        for leg in mapKitLegs {
            steps[steps.count - 1].distanceMeters += leg.distanceMeters
            // A leg with nothing to say is only distance toward the next one.
            guard !leg.instructions.isEmpty else { continue }
            steps.append(NavRouteStep(instructions: leg.instructions, distanceMeters: 0))
        }
        self.init(points: points, steps: steps, expectedTravelTime: expectedTravelTime)
    }

    /// Where each step starts, in distance along the drawn line. Step
    /// distances are scaled onto the line so a small disagreement between
    /// the two cannot skew the maneuvers.
    func stepStarts(cumulative: [Double]) -> [Double] {
        let polylineTotal = cumulative.last ?? 0
        let stepsTotal = steps.reduce(0) { $0 + $1.distanceMeters }
        var starts: [Double] = []
        var running = 0.0
        for step in steps {
            starts.append(stepsTotal > 0 ? running / stepsTotal * polylineTotal : running)
            running += step.distanceMeters
        }
        return starts
    }

    /// The shape of the road at each step's maneuver, for its icon.
    public var maneuvers: [NavManeuver] {
        let cumulative = NavGeometry.cumulativeLengths(of: points)
        let total = cumulative.last ?? 0
        return stepStarts(cumulative: cumulative).enumerated().map { index, start in
            if index == 0 { return .depart }
            // The arrival ends the line, so there is no bend to read.
            if index == steps.count - 1, total - start < 1 { return .arrive }
            return NavManeuver(turnDegrees: NavGeometry.maneuverBendDegrees(near: start, points: points, cumulative: cumulative))
        }
    }
}

/// A maneuver's direction, read from the bend in the route line. The line is
/// used rather than the instruction because MapKit localizes the text.
public enum NavManeuver: String, Equatable, Sendable {
    case depart, straight, slightLeft, slightRight, left, right, uTurn, arrive

    /// - Parameter turnDegrees: change of heading; right is positive.
    public init(turnDegrees: Double?) {
        guard let turnDegrees else {
            self = .straight
            return
        }
        switch abs(turnDegrees) {
        case ..<20: self = .straight
        case ..<50: self = turnDegrees < 0 ? .slightLeft : .slightRight
        case ..<150: self = turnDegrees < 0 ? .left : .right
        default: self = .uTurn
        }
    }

    public var symbolName: String {
        switch self {
        case .depart: return "location.north.line.fill"
        case .straight: return "arrow.up"
        case .slightLeft: return "arrow.up.left"
        case .slightRight: return "arrow.up.right"
        case .left: return "arrow.turn.up.left"
        case .right: return "arrow.turn.up.right"
        case .uTurn: return "arrow.uturn.down"
        case .arrive: return "flag.checkered"
        }
    }
}

extension NavGeometry {
    /// The bend for a maneuver placed at `distance`. Step distances and the
    /// drawn line can disagree by some meters, which puts the maneuver just
    /// off its corner, where the road reads as straight. So when it does,
    /// use the sharpest bend within `slack` meters. A bend at the point
    /// itself always wins, so closely spaced turns keep their own.
    static func maneuverBendDegrees(
        near distance: Double,
        points: [NavCoordinate],
        cumulative: [Double],
        slack: Double = 40
    ) -> Double? {
        let here = bendDegrees(at: distance, points: points, cumulative: cumulative)
        guard NavManeuver(turnDegrees: here) == .straight else { return here }
        let nearby = cumulative
            .filter { abs($0 - distance) <= slack }
            .compactMap { bendDegrees(at: $0, points: points, cumulative: cumulative) }
        return nearby.max { abs($0) < abs($1) } ?? here
    }

    /// Heading change across a point on the line, degrees in -180...180 with
    /// right positive. Headings are taken over `span` meters on each side so
    /// a rounded corner drawn as several short segments reads as one turn.
    static func bendDegrees(
        at distance: Double,
        points: [NavCoordinate],
        cumulative: [Double],
        span: Double = 25
    ) -> Double? {
        guard let total = cumulative.last, points.count == cumulative.count,
              let before = point(at: max(0, distance - span), points: points, cumulative: cumulative),
              let here = point(at: distance, points: points, cumulative: cumulative),
              let after = point(at: min(total, distance + span), points: points, cumulative: cumulative),
              distanceMeters(from: before, to: here) > 1, distanceMeters(from: here, to: after) > 1
        else { return nil }
        var turn = bearingDegrees(from: here, to: after) - bearingDegrees(from: before, to: here)
        while turn > 180 { turn -= 360 }
        while turn < -180 { turn += 360 }
        return turn
    }

    static func point(at distance: Double, points: [NavCoordinate], cumulative: [Double]) -> NavCoordinate? {
        guard let next = cumulative.firstIndex(where: { $0 >= distance }) else { return points.last }
        guard next > 0 else { return points.first }
        let length = cumulative[next] - cumulative[next - 1]
        let t = length > 0 ? (distance - cumulative[next - 1]) / length : 0
        let a = points[next - 1], b = points[next]
        var dLon = b.longitude - a.longitude
        if dLon > 180 { dLon -= 360 }
        if dLon < -180 { dLon += 360 }
        return NavCoordinate(latitude: a.latitude + (b.latitude - a.latitude) * t, longitude: a.longitude + dLon * t)
    }

    static func bearingDegrees(from a: NavCoordinate, to b: NavCoordinate) -> Double {
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        return atan2(sin(dLon) * cos(lat2), cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)) * 180 / .pi
    }
}

// MARK: - Spoken prompts

/// What a spoken prompt is for, which decides how it treats the one being read.
public enum NavVoicePriority: Int, Equatable, Sendable {
    /// The co-driver passing the time. Any prompt cuts it off.
    case chatter
    /// "In 500 feet, …"
    case advance
    /// Departure and arrival.
    case notice
    /// "Turn left …" now, and "Re-routing".
    case urgent

    /// True when a new prompt should cut off the one being spoken; false
    /// when it should wait its turn. An urgent prompt always goes first, and
    /// a newer advance notice replaces an older one, but an advance notice
    /// must never cut off the turn the driver is making.
    public func interrupts(_ speaking: NavVoicePriority) -> Bool {
        guard self != .chatter else { return false }
        return self == .urgent || speaking == .chatter || (self == .advance && speaking == .advance)
    }
}

// MARK: - Guidance engine

public struct NavigationEngine: Equatable, Sendable {
    public enum Phase: String, Equatable, Sendable {
        case enRoute
        /// Sustained fixes well off the line: the app should re-route.
        case offRoute
        case arrived
    }

    /// Events the app turns into banner changes and spoken prompts.
    public enum Prompt: Equatable, Sendable {
        /// Speak/show an advance notice for a maneuver. `bandMeters` is the
        /// threshold that fired (1000/400/150), so the app can speak the
        /// rounded band distance instead of a jittery live figure.
        case announce(stepIndex: Int, bandMeters: Double)
        /// The maneuver is at hand (within `maneuverLeadMeters`), or a fix
        /// jumped past it. Fires once per maneuver.
        case maneuverNow(stepIndex: Int)
        case offRoute
        case arrived
    }

    /// Cross-track beyond this counts toward off-route.
    public static let offRouteThresholdMeters = 45.0
    /// Consecutive off-line fixes required before declaring off-route, so one
    /// noisy fix in a parking lot cannot trigger a re-route.
    public static let offRouteFixCount = 3
    /// Remaining distance at or below this is arrival.
    public static let arrivalRadiusMeters = 30.0
    /// "Turn now" fires this far before the maneuver. At 1 Hz fixes, waiting
    /// for the point itself spoke the turn after the driver had passed it.
    public static let maneuverLeadMeters = 40.0
    /// Advance-notice bands, meters to the maneuver, ascending.
    public static let announceBandsMeters: [Double] = [150, 400, 1_000]

    public private(set) var phase: Phase = .enRoute
    /// The step whose segment is being traveled (its maneuver already
    /// happened, or is the departure instruction at index 0).
    public private(set) var currentStepIndex = 0
    public private(set) var distanceAlongMeters = 0.0
    public private(set) var crossTrackMeters = 0.0

    public let route: NavRoutePlan
    private let cumulative: [Double]
    let stepStarts: [Double]
    private let maneuvers: [NavManeuver]
    private var offRouteFixes = 0
    private var announced: Set<String> = []
    /// Highest step whose "now" prompt has fired.
    private var lastManeuverNow = 0

    public init(route: NavRoutePlan) {
        self.route = route
        cumulative = NavGeometry.cumulativeLengths(of: route.points)
        stepStarts = route.stepStarts(cumulative: cumulative)
        maneuvers = route.maneuvers
    }

    public var totalDistanceMeters: Double { cumulative.last ?? 0 }

    public var distanceRemainingMeters: Double {
        max(0, totalDistanceMeters - distanceAlongMeters)
    }

    public var progressFraction: Double {
        guard totalDistanceMeters > 0 else { return 0 }
        return min(1, max(0, distanceAlongMeters / totalDistanceMeters))
    }

    /// Expected time left, scaled from the route's expected travel time by
    /// the fraction of distance remaining. An estimate, labeled as such.
    public var estimatedTimeRemaining: TimeInterval {
        route.expectedTravelTime * (totalDistanceMeters > 0 ? distanceRemainingMeters / totalDistanceMeters : 0)
    }

    /// The step whose maneuver comes next, if any.
    public var nextStepIndex: Int? {
        let next = currentStepIndex + 1
        return next < route.steps.count ? next : nil
    }

    public var nextStep: NavRouteStep? {
        nextStepIndex.map { route.steps[$0] }
    }

    /// The shape of the next maneuver, for the banner's arrow.
    public var nextManeuver: NavManeuver? {
        nextStepIndex.flatMap { maneuver(at: $0) }
    }

    public func maneuver(at index: Int) -> NavManeuver? {
        maneuvers.indices.contains(index) ? maneuvers[index] : nil
    }

    public var currentStep: NavRouteStep? {
        route.steps.indices.contains(currentStepIndex) ? route.steps[currentStepIndex] : nil
    }

    /// Distance to the next maneuver point. Nil when no maneuver remains.
    public var distanceToNextManeuverMeters: Double? {
        guard let next = nextStepIndex, stepStarts.indices.contains(next) else { return nil }
        return max(0, stepStarts[next] - distanceAlongMeters)
    }

    /// How far until `update` next has something to say, so nothing else is
    /// started that would run into it. Nil once arrived.
    public var distanceToNextPromptMeters: Double? {
        guard phase != .arrived else { return nil }
        let arrival = max(0, distanceRemainingMeters - Self.arrivalRadiusMeters)
        guard let next = nextStepIndex, let distance = distanceToNextManeuverMeters else { return arrival }
        if next > lastManeuverNow {
            let band = Self.announceBandsMeters.last { $0 < distance && !announced.contains("\(next)-\($0)") }
            return min(arrival, max(0, distance - (band ?? Self.maneuverLeadMeters)))
        }
        // This turn has been called, so the one after it is next.
        guard stepStarts.indices.contains(next + 1) else { return arrival }
        let leg = stepStarts[next + 1] - stepStarts[next]
        return min(arrival, distance + max(0, leg - (Self.announceBandsMeters.last ?? 0)))
    }

    /// Coming up to a turn, or still in it.
    public var isNearManeuver: Bool {
        if let distance = distanceToNextManeuverMeters, distance <= 150 { return true }
        return currentStepIndex > 0 && distanceAlongMeters - stepStarts[currentStepIndex] < 60
    }

    /// All steps with the distance remaining to each maneuver point, for the
    /// maneuver list. The current step's own point is behind the driver.
    public var upcomingSteps: [(step: NavRouteStep, distanceMeters: Double)] {
        route.steps.enumerated().compactMap { index, step in
            guard index > currentStepIndex, stepStarts.indices.contains(index) else { return nil }
            return (step, max(0, stepStarts[index] - distanceAlongMeters))
        }
    }

    /// Feed one GPS fix. Returns the prompts this fix produced (usually none).
    @discardableResult
    public mutating func update(coordinate: NavCoordinate) -> [Prompt] {
        guard phase != .arrived else { return [] }
        guard let projection = NavGeometry.project(
            coordinate,
            onto: route.points,
            cumulative: cumulative,
            preferredDistanceAlong: distanceAlongMeters
        ) else { return [] }
        crossTrackMeters = projection.crossTrackMeters

        if projection.crossTrackMeters > Self.offRouteThresholdMeters {
            offRouteFixes += 1
            if offRouteFixes >= Self.offRouteFixCount, phase != .offRoute {
                phase = .offRoute
                return [.offRoute]
            }
            return []
        }
        offRouteFixes = 0
        if phase == .offRoute { phase = .enRoute }
        distanceAlongMeters = projection.distanceAlongMeters

        var prompts: [Prompt] = []

        // Advance through every maneuver point this fix has passed.
        while let next = nextStepIndex, stepStarts.indices.contains(next), distanceAlongMeters >= stepStarts[next] {
            currentStepIndex = next
            if next > lastManeuverNow {
                lastManeuverNow = next
                prompts.append(.maneuverNow(stepIndex: next))
            }
        }

        if let next = nextStepIndex, next > lastManeuverNow,
           let distance = distanceToNextManeuverMeters, distance <= Self.maneuverLeadMeters {
            lastManeuverNow = next
            prompts.append(.maneuverNow(stepIndex: next))
        }

        // Advance notice for the maneuver ahead, one band at a time. Once
        // "now" has been said, "in 500 feet" would contradict it.
        if let next = nextStepIndex, next > lastManeuverNow, let distance = distanceToNextManeuverMeters {
            for band in Self.announceBandsMeters where distance <= band {
                let key = "\(next)-\(band)"
                guard !announced.contains(key) else { continue }
                // This band covers every wider band too: a fix that jumps
                // from 1,200 m out to 300 m out announces the 400 band once,
                // not a stale 1,000 then 400. When a short leg starts just
                // outside a narrower band, say that one: 165 m out is
                // "in 500 feet", not the 400 m notice.
                let narrower = Self.announceBandsMeters.last { $0 < band }
                let spoken = narrower.flatMap { distance / $0 < band / distance ? $0 : nil } ?? band
                for wider in Self.announceBandsMeters where wider >= spoken {
                    announced.insert("\(next)-\(wider)")
                }
                prompts.append(.announce(stepIndex: next, bandMeters: spoken))
                break
            }
        }

        if distanceRemainingMeters <= Self.arrivalRadiusMeters {
            phase = .arrived
            prompts.append(.arrived)
        }
        return prompts
    }
}
