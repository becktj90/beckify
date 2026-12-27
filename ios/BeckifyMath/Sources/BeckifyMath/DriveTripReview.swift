import Foundation

/// Constant-space summary of the span from first movement to last movement.
/// A stop stays pending until the car moves again, so parking before departure
/// and reading the report after arrival never change the comparison.
public struct DriveTripReview: Equatable, Sendable {
    public private(set) var start: Date?
    public private(set) var end: Date?
    public private(set) var kilometers = 0.0
    public private(set) var peakKph = 0.0
    public private(set) var moving = 0.0
    public private(set) var stopped = 0.0
    public private(set) var stops = 0
    public private(set) var longestStop = 0.0

    private var pending = 0.0
    private var continuous = 0.0
    private var pendingLongest = 0.0
    private var pendingCount = 0

    public init() {}

    mutating func breakContinuity() {
        continuous = 0
    }

    mutating func add(from: Date, to: Date, averageKph: Double, peakKph: Double) {
        let seconds = to.timeIntervalSince(from)
        guard averageKph >= DriveTripStats.movingFloorKph else {
            guard start != nil else { return }
            pending += seconds
            // Count a stop only once it lasts three consecutive seconds.
            if continuous < 3, continuous + seconds >= 3 { pendingCount += 1 }
            continuous += seconds
            pendingLongest = max(pendingLongest, continuous)
            return
        }
        if start == nil { start = from }
        end = to
        moving += seconds
        kilometers += averageKph * seconds / 3600
        self.peakKph = max(self.peakKph, peakKph)
        stopped += pending
        stops += pendingCount
        longestStop = max(longestStop, pendingLongest)
        pending = 0
        continuous = 0
        pendingLongest = 0
        pendingCount = 0
    }

    public func summary(name: String = "") -> DriveTripSummary? {
        guard let start, let end, moving >= 5, kilometers > 0 else { return nil }
        return DriveTripSummary(
            name: String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)),
            start: start, elapsed: end.timeIntervalSince(start), kilometers: kilometers,
            moving: moving, stopped: stopped, stops: stops, longestStop: longestStop, peakKph: peakKph
        )
    }
}

/// Stored only on explicit save. No sample stream, coordinates or vehicle IDs.
public struct DriveTripSummary: Codable, Hashable, Identifiable, Sendable {
    public var id: Date { start }
    public let name: String
    public let start: Date
    public let elapsed: Double
    public let kilometers: Double
    public let moving: Double
    public let stopped: Double
    public let stops: Int
    public let longestStop: Double
    public let peakKph: Double
    /// 0 to 100 for the whole ride. Nil on trips saved before it existed, and
    /// on rides too short to score.
    public var driverScore: Double?

    public var missing: Double { max(0, elapsed - moving - stopped) }
    public var isComplete: Bool { missing < 0.001 }
    public var movingKph: Double { kilometers * 3600 / moving }

    public struct Difference: Equatable, Sendable {
        public let elapsed: Double
        public let distanceEffect: Double
        public let paceEffect: Double
        public let stopped: Double
    }

    /// Express the distance change at the reference drive's moving pace.
    /// The remaining moving-time change is due to pace. No attribution when
    /// either drive contains a gap. Allow only floating-point rounding noise.
    public func compared(to reference: Self) -> Difference? {
        guard isComplete, reference.isComplete,
              reference.kilometers > 0, reference.moving > 0 else { return nil }
        let samePace = kilometers / reference.kilometers * reference.moving
        return Difference(elapsed: elapsed - reference.elapsed,
                          distanceEffect: samePace - reference.moving,
                          paceEffect: moving - samePace,
                          stopped: stopped - reference.stopped)
    }
}

public struct DriveTripJournal: Equatable, Sendable {
    public static let limit = 50
    public private(set) var entries: [DriveTripSummary]

    public init(data: Data? = nil) {
        entries = data.flatMap { try? JSONDecoder().decode([DriveTripSummary].self, from: $0) } ?? []
    }

    public func encoded() throws -> Data { try JSONEncoder().encode(entries) }

    @discardableResult
    public mutating func save(_ trip: DriveTripSummary) -> Bool {
        guard entries.count < Self.limit, !entries.contains(where: { $0.id == trip.id }) else { return false }
        entries.insert(trip, at: 0)
        return true
    }

    public mutating func remove(_ id: DriveTripSummary.ID) {
        entries.removeAll { $0.id == id }
    }

    public struct Pattern: Equatable, Sendable {
        public let count: Int
        public let median: Double
        public let medianStopped: Double
        public let shortest: Double
        public let longest: Double
    }

    public func pattern(for trip: DriveTripSummary) -> Pattern? {
        guard !trip.name.isEmpty else { return nil }
        let group = entries.filter { $0.isComplete && $0.name.caseInsensitiveCompare(trip.name) == .orderedSame }
        guard group.count >= 3 else { return nil }
        func median(_ sorted: [Double]) -> Double {
            (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
        }
        let times = group.map(\.elapsed).sorted()
        return Pattern(count: times.count, median: median(times), medianStopped: median(group.map(\.stopped).sorted()),
                       shortest: times[0], longest: times[times.count - 1])
    }

    public func previous(for trip: DriveTripSummary) -> DriveTripSummary? {
        guard !trip.name.isEmpty else { return nil }
        return entries.first { $0.start < trip.start && $0.name.caseInsensitiveCompare(trip.name) == .orderedSame }
    }
}
