import Foundation

/// Tracks when each CarPlay screen may next change, so a screen updates as
/// soon as Apple's 10-second floor allows and never sooner.
///
/// Each screen has its own clock. A screen the driver opens is drawn with
/// current data (that is a response to a tap, not a periodic refresh) and
/// then waits its own full interval, without delaying or hurrying the
/// others.
public struct CarPlayPublishClock<Surface: Hashable> {
    private var last: [Surface: Date] = [:]

    public init() {}

    public func isDue(_ surface: Surface, now: Date) -> Bool {
        CarPlayPublishPolicy.shouldPublish(since: last[surface], now: now)
    }

    public mutating func mark(_ surface: Surface, at now: Date) {
        last[surface] = now
    }

    /// When to look again: the moment the earliest of `surfaces` comes due.
    /// If one is already due, its data had not changed, so look again after
    /// `idleRetry`. Aiming at the due moment is the point: re-checking on a
    /// free-running 1 s timer added up to a second to every interval.
    public func nextCheck(for surfaces: [Surface], now: Date, idleRetry: TimeInterval = 1) -> Date {
        let due = surfaces.map { surface -> Date in
            guard let at = last[surface], !isDue(surface, now: now) else { return now.addingTimeInterval(idleRetry) }
            return at.addingTimeInterval(CarPlayPublishPolicy.minimumInterval)
        }
        return due.min() ?? now.addingTimeInterval(idleRetry)
    }
}
