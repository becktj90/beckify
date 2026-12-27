import Foundation

/// Watches the battery or fuel level fall over distance, and reports a stretch
/// each time enough has gone to measure.
///
/// Stretches are short so that quitting the app loses little, and nothing has
/// to decide when a drive ends.
public struct ConsumptionMeter: Equatable, Sendable {
    public struct Sample: Equatable, Sendable {
        public let usedPercent: Double
        public let miles: Double
        /// Including stops in traffic, as a route's travel time does.
        public let seconds: Double

        public var averageKph: Double { miles * 1.609344 / seconds * 3_600 }
    }

    /// Longer than this between readings and distance has been missed.
    static let maximumGap: TimeInterval = 30
    /// Standing longer than this is parking, not traffic.
    static let maximumStop: TimeInterval = 300
    /// A rise past this share of the drop is charging or filling up, not regen
    /// or fuel sloshing.
    static let refillShare = 0.3

    /// Levels arrive in steps of about 0.4%, so a small drop is mostly rounding.
    public let minimumDrop: Double
    private var startPercent: Double?
    private var lowest = 100.0
    private var miles = 0.0
    private var seconds = 0.0
    private var stopped = 0.0
    private var lastAt: Date?

    public init(minimumDrop: Double) {
        self.minimumDrop = minimumDrop
    }

    public mutating func add(percent: Double?, speedKph: Double?, at: Date) -> Sample? {
        guard let percent, let speedKph, (0...100).contains(percent), speedKph.isFinite, speedKph >= 0 else { return nil }
        let elapsed = lastAt.map { at.timeIntervalSince($0) } ?? 0
        stopped = speedKph < 2 ? stopped + max(0, elapsed) : 0
        guard let start = startPercent, elapsed >= 0, elapsed <= Self.maximumGap,
              stopped <= Self.maximumStop, percent <= lowest + minimumDrop * Self.refillShare else {
            restart(at: at, percent: percent)
            return nil
        }
        lastAt = at
        lowest = min(lowest, percent)
        miles += speedKph / 1.609344 * elapsed / 3_600
        seconds += elapsed
        guard start - percent >= minimumDrop, miles >= 1, seconds > 0 else { return nil }
        let sample = Sample(usedPercent: start - percent, miles: miles, seconds: seconds)
        restart(at: at, percent: percent)
        return sample
    }

    private mutating func restart(at: Date, percent: Double) {
        startPercent = percent
        lowest = percent
        miles = 0
        seconds = 0
        lastAt = at
    }
}

/// How much this car really uses against its published figure.
///
/// Each stretch is compared with what the route estimate would have said for
/// its distance, average speed and temperature, so what is left is the car, its
/// load, its tires and its driver. Only running totals are kept: no places,
/// times or trips.
public struct LearnedEconomy: Codable, Equatable, Sendable {
    /// Both in miles' worth of the published figure, whatever the fuel.
    private var expected = 0.0
    private var actual = 0.0
    /// The published figure these were measured against.
    private var baseline = 0.0

    /// Before this much driving, nothing is claimed.
    static let minimumMiles = 50.0
    /// Older driving fades so that about this much counts.
    static let memoryMiles = 500.0
    /// Agreement with the published figure is assumed for this many miles, so
    /// a few odd stretches move it only a little.
    static let priorMiles = 25.0
    /// Past these a stretch says more about a bad reading than about the car.
    static let believable = 0.5...2.0

    public init() {}

    /// `fullAmount` is usable kWh or tank gallons, matching `published`.
    /// `rangeChange` is the temperature adjustment used for the estimate.
    public mutating func add(
        _ sample: ConsumptionMeter.Sample, fullAmount: Double, published: RouteEfficiency.Economy, rangeChange: Double? = nil
    ) {
        guard let perMile = published.amountPerMile, let adjusted = published.adjusted(rangeChange: rangeChange).amountPerMile,
              fullAmount.isFinite, fullAmount > 0, sample.miles > 0, sample.seconds > 0 else { return }
        let should = sample.miles * RouteEfficiency.relativeUse(published.shape, averageKph: sample.averageKph) * adjusted / perMile
        let did = sample.usedPercent / 100 * fullAmount / perMile
        guard should > 0, Self.believable.contains(did / should) else { return }
        if baseline != perMile { self = LearnedEconomy() }
        baseline = perMile
        expected += should
        actual += did
        if expected > Self.memoryMiles {
            actual *= Self.memoryMiles / expected
            expected = Self.memoryMiles
        }
    }

    /// Real use over published use, 1.1 for 10% more. Nil until there is
    /// enough driving, or when the published figure has changed.
    public func factor(for published: RouteEfficiency.Economy) -> Double? {
        guard let perMile = published.amountPerMile, perMile == baseline, expected >= Self.minimumMiles else { return nil }
        return (actual + Self.priorMiles) / (expected + Self.priorMiles)
    }

    public func summary(for published: RouteEfficiency.Economy) -> String? {
        factor(for: published).map {
            let percent = Int((($0 - 1) * 100).rounded())
            if percent == 0 { return "Tuned to your driving: matches the published figure" }
            return "Tuned to your driving: \(abs(percent))% \(percent > 0 ? "more" : "less") than published"
        }
    }
}

extension RouteEfficiency.Economy {
    /// kWh or gallons.
    var amountPerMile: Double? {
        func positive(_ value: Double?) -> Double? { value.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } }
        return positive(wattHoursPerMile).map { $0 / 1_000 } ?? positive(milesPerGallon).map { 1 / $0 }
    }

    /// The same car using `factor` times as much.
    public func scaled(by factor: Double) -> RouteEfficiency.Economy {
        guard factor.isFinite, factor > 0 else { return self }
        return .init(shape: shape, wattHoursPerMile: wattHoursPerMile.map { $0 * factor }, milesPerGallon: milesPerGallon.map { $0 / factor })
    }
}
