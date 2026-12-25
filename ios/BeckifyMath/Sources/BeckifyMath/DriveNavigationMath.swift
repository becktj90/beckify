import Foundation

/// Pure navigation math for Beckify Map: route geometry and the guidance
/// state machine. MapKit stays in the app target; everything here is plain
/// coordinates and distances, so the maneuver logic is unit-tested without a
/// map, a GPS, or a simulator.
///
/// Model: a route is a polyline plus steps in MKDirections' convention —
/// step *i*'s instruction is the maneuver at the step's start point, and its
/// `distanceMeters` is the distance to travel after that maneuver to reach
/// the next one. The engine projects each fix onto the polyline, works in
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
        /// The maneuver point has been reached; its instruction is now.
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
    /// Advance-notice bands, meters to the maneuver, ascending.
    public static let announceBandsMeters: [Double] = [150, 400, 1_000]

    public private(set) var phase: Phase = .enRoute
    /// The step whose segment is being traveled (its maneuver already
    /// happened, or is the departure instruction at index 0).
    public private(set) var currentStepIndex = 0
    public private(set) var distanceAlongMeters = 0.0
    public private(set) var crossTrackMeters = 0.0

    private let route: NavRoutePlan
    private let cumulative: [Double]
    private let stepStarts: [Double]
    private var offRouteFixes = 0
    private var announced: Set<String> = []

    public init(route: NavRoutePlan) {
        self.route = route
        cumulative = NavGeometry.cumulativeLengths(of: route.points)
        // Step boundaries in polyline-distance space: scale the step
        // distances onto the drawn line's length.
        let polylineTotal = cumulative.last ?? 0
        let stepsTotal = route.steps.reduce(0) { $0 + $1.distanceMeters }
        var starts: [Double] = []
        var running = 0.0
        for step in route.steps {
            starts.append(stepsTotal > 0 ? running / stepsTotal * polylineTotal : running)
            running += step.distanceMeters
        }
        stepStarts = starts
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

    public var currentStep: NavRouteStep? {
        route.steps.indices.contains(currentStepIndex) ? route.steps[currentStepIndex] : nil
    }

    /// Distance to the next maneuver point. Nil when no maneuver remains.
    public var distanceToNextManeuverMeters: Double? {
        guard let next = nextStepIndex, stepStarts.indices.contains(next) else { return nil }
        return max(0, stepStarts[next] - distanceAlongMeters)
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
            prompts.append(.maneuverNow(stepIndex: next))
        }

        // Advance notice for the maneuver ahead, one band at a time.
        if let next = nextStepIndex, let distance = distanceToNextManeuverMeters {
            for band in Self.announceBandsMeters where distance <= band {
                let key = "\(next)-\(band)"
                guard !announced.contains(key) else { continue }
                // This band covers every wider band too: a fix that jumps
                // from 1,200 m out to 300 m out announces the 400 band once,
                // not a stale 1,000 then 400.
                for wider in Self.announceBandsMeters where wider >= band {
                    announced.insert("\(next)-\(wider)")
                }
                prompts.append(.announce(stepIndex: next, bandMeters: band))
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
