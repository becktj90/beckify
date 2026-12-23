import ActivityKit
import Foundation

/// Lock Screen trip card. Starts while the car reports movement over OBD,
/// ends when the trip is saved, reset, paused, or parked for 10 minutes.
final class DriveLiveActivity {
    private var activity: Activity<DriveActivityAttributes>?
    private var lastMoving = Date.distantPast
    private var lastSent = Date.distantPast
    private var lastAttempt = Date.distantPast

    var isActive: Bool { activity?.activityState == .active || activity?.activityState == .stale }

    func update(startedAt: Date?, obdKph: Double?, distance: String, now: Date = Date()) {
        if let obdKph, obdKph >= 2 { lastMoving = now }
        guard let startedAt else { return end() }
        let content = ActivityContent(
            state: DriveActivityAttributes.ContentState(distance: distance),
            staleDate: now.addingTimeInterval(60)
        )
        if let activity, isActive {
            if now.timeIntervalSince(lastMoving) > 600 { return end() }
            guard now.timeIntervalSince(lastSent) >= 5 else { return }
            lastSent = now
            Task { await activity.update(content) }
        } else if now.timeIntervalSince(lastMoving) < 5,
                  now.timeIntervalSince(lastAttempt) >= 30,
                  ActivityAuthorizationInfo().areActivitiesEnabled {
            // A request only succeeds in the foreground; CarPlay-only drives retry later.
            lastAttempt = now
            lastSent = now
            activity = try? Activity.request(
                attributes: DriveActivityAttributes(startedAt: startedAt),
                content: content
            )
        }
    }

    func end() {
        lastAttempt = .distantPast
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    /// Clears a card left over from a run the system terminated.
    static func endOrphans() {
        Task {
            for activity in Activity<DriveActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
