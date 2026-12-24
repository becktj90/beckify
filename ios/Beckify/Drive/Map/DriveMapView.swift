import BeckifyMath
import SwiftUI

/// Beckify Map: the navigation mode of the Drive experience. The map is
/// centered on the driver, the live telemetry ribbon rides along the
/// bottom at the phone's native data rate, and the vehicle picker switches
/// the same shared profile the dashboard uses — one selection, every
/// surface (see `OBDBluetoothSession.select(profile:)`).
///
/// Search and routing (MKDirections with alternates) live in
/// `DriveMapModel`; guidance layers onto this view next.
struct DriveMapView: View {
    @StateObject private var model: DashboardModel
    @StateObject private var preferences: DashboardPreferences

    init(
        model: @autoclosure @escaping () -> DashboardModel = .shared,
        preferences: @autoclosure @escaping () -> DashboardPreferences = .shared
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

    @StateObject private var mapModel = DriveMapModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            MapSurfaceView(
                routeLines: mapModel.routeLines,
                destination: mapModel.destinationCoordinate,
                followsUser: mapModel.followsUser
            ) {
                mapModel.followsUser = false
            }
            .ignoresSafeArea()

            VStack(spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    vehicleMenu
                    Spacer()
                    searchButton
                }
                Spacer()
                if mapModel.isRouting {
                    routingChip
                }
                if sensors.locationAccess != .allowed {
                    locationCard
                }
                if mapModel.phase == .planning, !mapModel.routes.isEmpty {
                    routePanel
                }
                MapTelemetryRibbon(model: model, units: preferences.units)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)

            if !mapModel.followsUser {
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
        .onChange(of: sensors.coordinate) { _, coordinate in
            guard let coordinate else { return }
            mapModel.locationUpdated(coordinate)
        }
        .sheet(isPresented: $mapModel.showingSearch) {
            MapSearchSheet(model: mapModel)
        }
        .alert("No route found", isPresented: Binding(
            get: { mapModel.routeError != nil },
            set: { if !$0 { mapModel.routeError = nil } }
        )) {
            Button("OK", role: .cancel) { mapModel.routeError = nil }
        } message: {
            Text(mapModel.routeError ?? "")
        }
    }

    private var searchButton: some View {
        Button {
            mapModel.showingSearch = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                Text(mapModel.destinationName ?? "Where to?")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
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
        .accessibilityLabel("Search for a destination")
    }

    private var routingChip: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text("Finding routes…")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(DriveTheme.text)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .driveCard(cornerRadius: 16)
    }

    // MARK: Route planning

    private var routePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(mapModel.routes) { route in
                Button {
                    mapModel.select(route)
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(route.summary)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(DriveTheme.text)
                                .lineLimit(1)
                            Text(routeDetail(route))
                                .font(.caption)
                                .foregroundStyle(DriveTheme.muted)
                        }
                        Spacer()
                        if route.id == mapModel.selectedRouteID {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(DriveTheme.accent)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                        shape.fill(route.id == mapModel.selectedRouteID ? DriveTheme.elevated : Color.clear)
                    }
                }
                .buttonStyle(.plain)
            }
            Button {
                mapModel.cancelPlanning()
            } label: {
                Text("Cancel")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DriveTheme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                        shape.fill(DriveTheme.elevated)
                    }
            }
        }
        .padding(12)
        .driveCard(cornerRadius: 18)
    }

    private func routeDetail(_ route: MapRoute) -> String {
        let distanceKm = route.plan.totalDistanceMeters / 1_000
        let shown = preferences.units.distance(fromKilometers: distanceKm)
        let eta = Date.now.addingTimeInterval(route.plan.expectedTravelTime)
        let etaText = eta.formatted(date: .omitted, time: .shortened)
        return "\(String(format: "%.1f", shown)) \(preferences.units.distanceLabel) · arrive \(etaText)"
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
            mapModel.followsUser = true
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
