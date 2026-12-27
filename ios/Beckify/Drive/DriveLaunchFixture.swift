#if DEBUG
import BeckifyMath
import Foundation

/// Debug-only launch arguments for the CI screenshot job:
/// `-BeckifyDriveFixture boltDriving` opens a fixture state (see
/// `DashboardScenario`), `-BeckifyDriveScroll energy` scrolls to a section, and
/// `-BeckifyDriveCarPlayPreview YES` shows the CarPlay gauge tiles.
///
/// Shared by the Beckify and BeckifyDrive targets: `DashboardView` reads
/// `scrollSection` in both apps, so the fixture lives with the shared Drive
/// sources rather than in either app's entry point.
enum DriveLaunchFixture {
    static var carPlayPreview: Bool {
        UserDefaults.standard.bool(forKey: "BeckifyDriveCarPlayPreview")
    }

    /// Drives the seeded route on the car's screen, from sample coordinates
    /// instead of the phone's.
    static var carPlayDemo: Bool {
        UserDefaults.standard.bool(forKey: "BeckifyCarPlayDemo")
    }

    static var mapPreview: Bool {
        UserDefaults.standard.bool(forKey: "BeckifyDriveMapPreview")
    }

    static var scenario: DashboardScenario? {
        UserDefaults.standard.string(forKey: "BeckifyDriveFixture").flatMap(DashboardScenario.init(rawValue:))
    }

    static var scrollSection: DashboardSection? {
        UserDefaults.standard.string(forKey: "BeckifyDriveScroll").flatMap(DashboardSection.init(rawValue:))
    }
}
#endif
