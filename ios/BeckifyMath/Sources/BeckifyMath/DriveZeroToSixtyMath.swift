import Foundation

/// Standstill-to-60 mph timer for Drive. Fed once a second with the best
/// speed the phone has (OBD preferred, GPS fallback — the same `liveSpeed`
/// the trip stats consume), in km/h like every other Drive tracker.
///
/// A run only counts when it is a genuine launch: the car must first be
/// confirmed at a standstill (two consecutive samples at or below the trip
/// stats' moving floor), then reach 60 mph without the signal dropping out
/// and without returning to a standstill. Both ends of the run are timed by
/// linear interpolation between the samples that straddle the threshold, so
/// the 1 Hz feed does not quantize the result to whole seconds. A single
/// noisy sample cannot record a time: reaching the target in under
/// `minimumPlausibleSeconds` is rejected as a spike, and a run that takes
/// longer than `maximumRunSeconds` is traffic, not a launch.
public struct ZeroToSixtyTimer: Equatable, Sendable {
    public enum Phase: String, Equatable, Sendable {
        /// No speed signal yet, or none since the last dropout.
        case waiting
        /// Standstill confirmed; the next movement starts the clock.
        case armed
        /// Moving after a confirmed standstill, below 60 mph.
        case running
        /// A run is recorded. Re-arms at the next confirmed standstill.
        case finished
    }

    /// 60 mph in km/h.
    public static let targetKph = 60 * DriveUnitPreference.kmPerMile
    /// At or below this the car counts as stopped (the trip stats' floor).
    public static let standstillKph = DriveTripStats.movingFloorKph
    /// Consecutive standstill samples required to arm.
    public static let standstillSamples = 2
    /// A longer silence than this breaks a run (the trip stats' gap rule).
    public static let maxGap = DriveTripStats.maxGap
    /// Faster than any production-car launch; a shorter "run" is a
    /// speed spike, not a launch.
    public static let minimumPlausibleSeconds: TimeInterval = 1.5
    /// A run still going after this long is stop-and-go traffic.
    public static let maximumRunSeconds: TimeInterval = 90

    public private(set) var phase: Phase = .waiting
    /// The most recent completed run, seconds. Kept across re-arms.
    public private(set) var lastRunSeconds: TimeInterval?
    /// The fastest completed run since this timer was created.
    public private(set) var bestRunSeconds: TimeInterval?
    public private(set) var completedRuns = 0

    private var standstillCount = 0
    private var runStartedAt: Date?
    private var lastAt: Date?
    private var lastSpeedKph: Double?

    public init() {}

    /// Elapsed time of the run in progress, for a live readout.
    public func elapsed(now: Date) -> TimeInterval? {
        guard phase == .running, let runStartedAt else { return nil }
        return max(0, now.timeIntervalSince(runStartedAt))
    }

    public mutating func add(speedKph: Double?, at: Date) {
        guard at.timeIntervalSinceReferenceDate.isFinite,
              lastAt.map({ at > $0 }) ?? true else { return }
        guard let speedKph, speedKph.isFinite, speedKph >= 0, speedKph <= 300 else {
            breakContinuity()
            lastAt = at
            lastSpeedKph = nil
            return
        }
        if let lastAt, at.timeIntervalSince(lastAt) > Self.maxGap {
            breakContinuity()
        }
        let previousAt = lastAt
        let previousSpeed = lastSpeedKph
        defer {
            lastAt = at
            lastSpeedKph = speedKph
        }

        switch phase {
        case .waiting, .finished:
            if speedKph <= Self.standstillKph {
                standstillCount += 1
                if standstillCount >= Self.standstillSamples { phase = .armed }
            } else {
                standstillCount = 0
            }
        case .armed:
            if speedKph <= Self.standstillKph {
                standstillCount += 1
            } else {
                // Launch: back-time the start to the interpolated moment
                // the car crossed the standstill floor.
                runStartedAt = Self.crossingTime(
                    from: previousSpeed, at: previousAt,
                    to: speedKph, at: at,
                    threshold: Self.standstillKph
                ) ?? at
                phase = .running
                checkFinish(speedKph: speedKph, previousSpeed: previousSpeed, previousAt: previousAt, at: at)
            }
        case .running:
            if speedKph <= Self.standstillKph {
                // Stopped short of 60: not a run. The car is at a
                // standstill again, so stay armed for the next launch.
                runStartedAt = nil
                standstillCount = 1
                phase = .armed
            } else if let started = runStartedAt, at.timeIntervalSince(started) > Self.maximumRunSeconds {
                runStartedAt = nil
                standstillCount = 0
                phase = .waiting
            } else {
                checkFinish(speedKph: speedKph, previousSpeed: previousSpeed, previousAt: previousAt, at: at)
            }
        }
    }

    public mutating func reset() {
        self = ZeroToSixtyTimer()
    }

    /// Signal lost or went quiet mid-run: the run is discarded and the
    /// timer must see a fresh confirmed standstill before it can arm.
    /// A recorded result survives — it was earned with signal present.
    private mutating func breakContinuity() {
        runStartedAt = nil
        standstillCount = 0
        if phase != .finished { phase = .waiting }
    }

    private mutating func checkFinish(speedKph: Double, previousSpeed: Double?, previousAt: Date?, at: Date) {
        guard speedKph >= Self.targetKph, let started = runStartedAt else { return }
        let crossedAt = Self.crossingTime(
            from: previousSpeed, at: previousAt,
            to: speedKph, at: at,
            threshold: Self.targetKph
        ) ?? at
        let elapsed = crossedAt.timeIntervalSince(started)
        runStartedAt = nil
        standstillCount = 0
        guard elapsed >= Self.minimumPlausibleSeconds else {
            // One-sample spike to 60+: not a launch. Require a fresh
            // standstill before timing anything else.
            phase = .waiting
            return
        }
        lastRunSeconds = elapsed
        bestRunSeconds = min(bestRunSeconds ?? elapsed, elapsed)
        completedRuns += 1
        phase = .finished
    }

    /// The moment a linearly interpolated speed crossed `threshold`
    /// between two samples. Nil when the crossing cannot be placed
    /// (missing or flat samples); callers fall back to the later sample.
    private static func crossingTime(
        from startSpeed: Double?, at startAt: Date?,
        to endSpeed: Double, at endAt: Date,
        threshold: Double
    ) -> Date? {
        guard let startSpeed, let startAt, endSpeed != startSpeed else { return nil }
        let fraction = (threshold - startSpeed) / (endSpeed - startSpeed)
        guard fraction.isFinite, fraction >= 0, fraction <= 1 else { return nil }
        return startAt.addingTimeInterval(endAt.timeIntervalSince(startAt) * fraction)
    }
}
