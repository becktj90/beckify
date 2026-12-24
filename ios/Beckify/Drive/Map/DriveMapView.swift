import BeckifyMath
import SwiftUI

/// Beckify Map: the navigation mode of the Drive experience. The map is
/// centered on the driver, the live telemetry ribbon rides along the
/// bottom at the phone's native data rate, and the vehicle picker switches
/// the same shared profile the dashboard uses — one selection, every
/// surface (see `OBDBluetoothSession.select(profile:)`).
///
/// Search, routing, and guidance layer onto this shell in follow-up work;
/// the map model owns that state.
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
    @ObservedObject var vehicleStore = VehicleSelectionStore.shared

    @StateObject private var mapModel = DriveMapModel()
    @State private var showingVehiclePicker = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            MapSurfaceView(
                routeLines: mapModel.routeLines,
                destination: mapModel.destinationCoordinate,
                followsUser: mapModel.followsUser || mapModel.phase == .guiding
            ) {
                mapModel.followsUser = false
            }
            .ignoresSafeArea()

            VStack(spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    vehicleMenu
                    Spacer()
                    if mapModel.phase == .browsing {
                        searchButton
                    }
                }

                if mapModel.phase == .guiding {
                    guidanceBanner
                }
                Spacer()

                if mapModel.isRouting, mapModel.phase != .guiding {
                    routingChip
                }
                if sensors.locationAccess != .allowed {
                    locationCard
                }
                if mapModel.phase == .planning, !mapModel.routes.isEmpty {
                    routePanel
                }
                if mapModel.phase == .arrived {
                    arrivedCard
                }
                MapTelemetryRibbon(model: model, units: preferences.units)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)

            if !mapModel.followsUser, mapModel.phase != .guiding {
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
        .onAppear {
            model.attach(.phone)
            mapModel.units = preferences.units
        }
        .onDisappear { model.detach(.phone) }
        .onChange(of: preferences.units) { _, units in
            mapModel.units = units
        }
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
        .sheet(isPresented: $showingVehiclePicker) {
            VehicleSelectionSheet(dashboard: model, store: vehicleStore)
        }
        .sheet(isPresented: $mapModel.showingSteps) {
            MapStepsSheet(model: mapModel, units: preferences.units)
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

    // MARK: Top bar

    /// The vehicle selection, bound to the shared session profile. Every
    /// Drive surface — dashboard, CarPlay, this map — reads the same
    /// selection, so switching here switches everywhere, and the telemetry
    /// ribbon's cell set follows the newly selected vehicle's layout.
    /// The vehicle control opens the general vehicle catalog (any
    /// CarPlay-capable car, plus custom entries). The label shows the
    /// selected vehicle, falling back to the active OBD profile's title
    /// before any selection has been made.
    private var vehicleMenu: some View {
        Button {
            showingVehiclePicker = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "car.fill")
                Text(vehicleStore.selection?.displayName ?? model.profile.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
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
        .accessibilityValue(vehicleStore.selection?.displayName ?? model.profile.title)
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
            HStack(spacing: 10) {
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
                Button {
                    mapModel.startGuidance()
                } label: {
                    Label("Go", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background {
                            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                            shape.fill(DriveTheme.accent)
                        }
                }
            }
        }
        .padding(12)
        .driveCard(cornerRadius: 18)
    }

    private func routeDetail(_ route: MapRoute) -> String {
        let distance = route.plan.totalDistanceMeters / 1_000
        let shown = preferences.units.distance(fromKilometers: distance)
        let eta = Date.now.addingTimeInterval(route.plan.expectedTravelTime)
        let etaText = eta.formatted(date: .omitted, time: .shortened)
        return "\(String(format: "%.1f", shown)) \(preferences.units.distanceLabel) · arrive \(etaText)"
    }

    // MARK: Guidance

    private var guidanceBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            if mapModel.isRerouting {
                Label("Re-routing…", systemImage: "arrow.triangle.2.circlepath")
                    .font(.headline)
                    .foregroundStyle(DriveTheme.text)
            } else if let step = mapModel.engine?.nextStep ?? mapModel.engine?.currentStep {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "arrow.turn.up.right")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(DriveTheme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        if let distance = mapModel.engine?.distanceToNextManeuverMeters {
                            Text(distanceText(distance))
                                .font(.title3.weight(.bold))
                                .foregroundStyle(DriveTheme.text)
                        }
                        Text(step.instructions)
                            .font(.subheadline)
                            .foregroundStyle(DriveTheme.text)
                            .lineLimit(2)
                    }
                }
            }
            HStack(spacing: 14) {
                if let engine = mapModel.engine {
                    Label(arrivalText(engine), systemImage: "flag.checkered")
                    Label(distanceText(engine.distanceRemainingMeters), systemImage: "road.lanes")
                }
                Spacer()
                Button {
                    mapModel.voiceEnabled.toggle()
                } label: {
                    Label(
                        mapModel.voiceEnabled ? "Voice on" : "Voice off",
                        systemImage: mapModel.voiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill"
                    )
                    .labelStyle(.iconOnly)
                }
                .accessibilityLabel(mapModel.voiceEnabled ? "Mute voice guidance" : "Unmute voice guidance")
                Button {
                    mapModel.showingSteps = true
                } label: {
                    Label("Steps", systemImage: "list.bullet")
                }
                Button(role: .destructive) {
                    mapModel.endGuidance()
                } label: {
                    Text("End")
                        .font(.subheadline.weight(.semibold))
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(DriveTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .driveCard(cornerRadius: 18)
    }

    private func arrivalText(_ engine: NavigationEngine) -> String {
        let eta = Date.now.addingTimeInterval(engine.estimatedTimeRemaining)
        return eta.formatted(date: .omitted, time: .shortened)
    }

    private func distanceText(_ meters: Double) -> String {
        let units = preferences.units
        if units.speed == .mph {
            let feet = meters / DriveUnitPreference.metersPerFoot
            if feet < 1_000 { return "\(Int((feet / 10).rounded() * 10)) ft" }
            return String(format: "%.1f mi", meters / 1_000 / DriveUnitPreference.kmPerMile)
        }
        if meters < 1_000 { return "\(Int((meters / 10).rounded() * 10)) m" }
        return String(format: "%.1f km", meters / 1_000)
    }

    private var arrivedCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "flag.checkered.circle.fill")
                .font(.title2)
                .foregroundStyle(DriveTheme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("You've arrived")
                    .font(.headline)
                    .foregroundStyle(DriveTheme.text)
                if let name = mapModel.destinationName {
                    Text(name)
                        .font(.subheadline)
                        .foregroundStyle(DriveTheme.muted)
                        .lineLimit(1)
                }
            }
            Spacer()
            Button("Done") { mapModel.dismissArrival() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DriveTheme.accent)
        }
        .padding(14)
        .driveCard(cornerRadius: 18)
    }
}
