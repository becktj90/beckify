import Foundation

/// Whether the running app may turn on background location updates.
///
/// `CLLocationManager.allowsBackgroundLocationUpdates = true` raises
/// `NSInternalInconsistencyException` unless the app declares the `location`
/// background mode, so shared Drive code must ask before setting it.
public enum BackgroundLocationPolicy {
    /// - Parameter infoPlistModes: the raw `UIBackgroundModes` value.
    public static func isDeclared(infoPlistModes: Any?) -> Bool {
        (infoPlistModes as? [String])?.contains("location") ?? false
    }
}
