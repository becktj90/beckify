import BeckifyMath
import Foundation

#if DEBUG
/// Debug-only launch arguments for the CI screenshot job:
/// `-BeckifyDriveFixture boltDriving` opens a fixture state (see
/// `DashboardScenario`), `-BeckifyDriveScroll energy` scrolls to a section, and
/// `-BeckifyDriveCarPlayPreview YES` shows the CarPlay gauge tiles.
enum DriveLaunchFixture {
    static var carPlayPreview: Bool {
        UserDefaults.standard.bool(forKey: "BeckifyDriveCarPlayPreview")
    }

    static var scenario: DashboardScenario? {
        UserDefaults.standard.string(forKey: "BeckifyDriveFixture").flatMap(DashboardScenario.init(rawValue:))
    }

    static var scrollSection: DashboardSection? {
        UserDefaults.standard.string(forKey: "BeckifyDriveScroll").flatMap(DashboardSection.init(rawValue:))
    }
}
#endif
