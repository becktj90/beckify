#if DEBUG
import BeckifyMath
import SwiftUI

/// Screenshot fixture for the CI drive-screenshots job
/// (`-BeckifyDriveMapPreview YES`): the real map screen mid-guidance —
/// reskinned muted map, neon route, destination plaque, guidance banner,
/// telemetry ribbon — over fixture telemetry, so the look can be judged
/// from the job's artifacts without a build. Debug only.
struct MapFixtureView: View {
    var body: some View {
        DriveMapView(
            model: DashboardFixtures.model(
                profile: .boltEV,
                book: DashboardFixtures.book([
                    .speedKph: 96, .displayedSocPercent: 72, .packTempC: 28, .hvCurrentAmps: 84.5,
                    .capacityAh: 165.4, .hybridRemainingLifeHDPercent: 92.4, .motorTempC: 56,
                    .moduleVolts: 14.0, .ambientC: 21,
                ]),
                live: true,
                planning: PlanningInputs(usableKWh: 65, whPerMile: 280),
                trip: DashboardFixtures.trip(minutes: 34, kph: 88),
                tripSource: .obd,
                sensors: fixtureSensors
            ),
            preferences: DashboardPreferences(preview: DashboardFixtures.usUnits),
            mapModel: { DriveMapModel.guidanceFixture() }
        )
    }

    /// On the fixture route, eastbound, so the map centers where the
    /// guidance engine thinks the driver is.
    private var fixtureSensors: PhoneSensorStore.PreviewValues {
        var values = PhoneSensorStore.PreviewValues()
        values.coordinate = DriveGeoPoint(latitude: 28.0836, longitude: -80.5988)
        values.gpsSpeedKph = 96
        values.courseDegrees = 90
        values.headingDegrees = 90
        return values
    }
}
#endif
