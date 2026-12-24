import BeckifyMath
import SwiftUI

/// Beckify Map: the navigation mode of the Drive experience. The map is
/// centered on the driver, the live telemetry ribbon rides along the
/// bottom at the phone's native data rate, and the vehicle picker switches
/// the same shared profile the dashboard uses — one selection, every
/// surface (see `OBDBluetoothSession.select(profile:)`).
///
/// This shell is the browsing state; search, routing, and guidance layer
/// onto it in follow-up work.
struct DriveMapView: View {
    @StateObject private var model: DashboardModel
    @StateObject private var preferences: DashboardPreferences

    init(
        model: @autoclosure @escaping () -> DashboardModel = .shared,
        preferences: @autoclosure @escaping () -> DashboardPreferences = DashboardPreferences()
    ) {
        _model = StateObject(wrappedValue: model())
        _preferences = StateObject(wrappedValue: preferences())
    }

    var body: some View {
        DriveMapContent(model: model, sensors: model.sensors, preferences: preferences)
            .preferredColorScheme(preferences.appearance == .dark ? .dark : nil)
    }
}

private struct DriveMapContent: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var sensors: PhoneSensorStore
    @ObservedObject var preferences: DashboardPreferences

    @State private var followsUser = true
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            MapSurfaceView(routeLines: [], destination: nil, followsUser: followsUser) {
                followsUser = false
            }
            .ignoresSafeArea()

            VStack(spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    vehicleMenu
                    Spacer()
                }
                Spacer()
                if sensors.locationAccess != .allowed {
                    locationCard
                }
                MapTelemetryRibbon(model: model, units: preferences.units)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)

            if !followsUser {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        followButton
                    }
                }
                .padding(.trailing, 12)
                .padding(.bottom, 118)
            }
        }
        .onAppear { model.attach(.phone) }
        .onDisappear { model.detach(.phone) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.attach(.phone)
            } else {
                model.detach(.phone)
            }
        }
    }

    // MARK: Vehicle

    /// The vehicle selection, bound to the shared session profile. Every
    /// Drive surface — dashboard, CarPlay, this map — reads the same
    /// selection, so switching here switches everywhere, and the telemetry
    /// ribbon's cell set follows the newly selected vehicle's layout.
    private var vehicleMenu: some View {
        Menu {
            ForEach(VehicleProfile.allCases, id: \.self) { profile in
                Button {
                    model.session?.select(profile: profile)
                } label: {
                    if profile == model.profile {
                        Label(profile.title, systemImage: "checkmark")
                    } else {
                        Text(profile.title)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "car.fill")
                Text(model.profile.title)
                    .font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.bold))
            }
            .foregroundStyle(DriveTheme.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background {
                let shape = Capsule()
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(DriveTheme.surface)
                }
                .overlay(shape.strokeBorder(DriveTheme.stroke, lineWidth: 1))
                .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 3)
            }
        }
        .accessibilityLabel("Vehicle")
        .accessibilityValue(model.profile.title)
    }

    private var followButton: some View {
        Button {
            followsUser = true
        } label: {
            Image(systemName: "location.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(DriveTheme.accent)
                .frame(width: 42, height: 42)
                .background {
                    let shape = Circle()
                    ZStack {
                        shape.fill(.ultraThinMaterial)
                        shape.fill(DriveTheme.surface)
                    }
                    .overlay(shape.strokeBorder(DriveTheme.stroke, lineWidth: 1))
                    .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 3)
                }
        }
        .accessibilityLabel("Center on my location")
    }

    // MARK: Location permission

    @ViewBuilder private var locationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Location is off for the map", systemImage: "location.slash")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DriveTheme.text)
            Text(locationCardText)
                .font(.footnote)
                .foregroundStyle(DriveTheme.muted)
            if sensors.locationAccess == .notAsked {
                Button("Use my location") { sensors.requestLocation() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DriveTheme.accent)
            } else if sensors.locationAccess == .denied {
                Button("Open Settings") { sensors.openSettings() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DriveTheme.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .driveCard(cornerRadius: 18)
    }

    private var locationCardText: String {
        switch sensors.locationAccess {
        case .notAsked:
            return "Beckify Map centers on you, reads GPS speed for the telemetry below, and routes from where you are. Location stays on the phone."
        case .denied:
            return "Without location the map can't center on you, GPS speed is unavailable, and routing has no starting point."
        case .unavailable:
            return "This device isn't reporting location, so the map can't center on you or read GPS speed."
        case .allowed:
            return ""
        }
    }
}
