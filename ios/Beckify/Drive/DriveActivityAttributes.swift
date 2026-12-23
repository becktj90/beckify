import ActivityKit
import Foundation

/// Shared by the app and the widget extension.
struct DriveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Already in the user's unit, e.g. "12.4 mi".
        var distance: String
    }
    var startedAt: Date
}
