import BeckifyMath
import SwiftUI

/// Beckify Map: the navigation mode of the Drive experience — MapKit
/// search, routing with alternates, and turn-by-turn guidance, reskinned
/// in the retro Beckify theme, with the live telemetry ribbon along the
/// bottom at the phone's native data rate. The vehicle control opens the
/// general vehicle catalog; one selection drives every surface (see
/// `VehicleSelectionStore`).
struct DriveMapView: View {
    @StateObject private var model: DashboardModel
    @StateObject private var preferences: DashboardPreferences
    private let mapModelFactory: @MainActor () -> DriveMapModel

    init(
        model: @autoclosure @escaping () -> DashboardModel = .shared,
        preferences: @autoclosure @escaping () -> DashboardPreferences = .shared,
        mapModel: @escaping @MainActor () -> DriveMapModel = { .shared }
    ) {
        _model = StateObject(wrappedValue: model())
        _preferences = StateObject(wrappedValue: preferences())
        mapModelFactory = mapModel
    }

    var body: some View {
        DriveMapContent(model: model, sensors: model.sensors, preferences: preferences, makeMapModel: mapModelFactory)
            .preferredColorScheme(.dark) // The map is always dark: retro green-on-black, both appearances.
            // Inside a tab the line above does not reach the theme's colors,
            // which left dark text on the dark cards in light mode.
            .environment(\.colorScheme, .dark)
    }
}

private struct DriveMapContent: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var sensors: PhoneSensorStore
    @ObservedObject var preferences: DashboardPreferences
    @ObservedObject var vehicleStore = VehicleSelectionStore.shared

    @StateObject private var mapModel: DriveMapModel
    @State private var showingVehiclePicker = false
    @State private var showingReadings = false

    init(
        model: DashboardModel,
        sensors: PhoneSensorStore,
        preferences: DashboardPreferences,
        makeMapModel: @escaping @MainActor () -> DriveMapModel
    ) {
        self.model = model
        self.sensors = sensors
        self.preferences = preferences
        _mapModel = StateObject(wrappedValue: makeMapModel())
    }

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

                if !mapModel.followsUser, mapModel.phase != .guiding {
                    HStack {
                        Spacer()
                        followButton
                    }
                }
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
                MapTelemetryRibbon(model: model, units: preferences.units, readings: preferences.mapReadings) {
                    showingReadings = true
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
        .onAppear {
            mapModel.connect(to: model)
            mapModel.units = preferences.units
        }
        .activeWhileVisible { model.attach(.phoneMap) } stop: { model.detach(.phoneMap) }
        .onChange(of: preferences.units) { _, units in
            mapModel.units = units
        }
        .sheet(isPresented: $mapModel.showingSearch) {
            MapSearchSheet(model: mapModel)
        }
        .onAppear { VehiclePrompt.askOnce(model) { showingVehiclePicker = true } }
        .sheet(isPresented: $showingVehiclePicker) {
            VehicleSelectionSheet(dashboard: model, store: vehicleStore, overMap: true)
        }
        .sheet(isPresented: $showingReadings) {
            MapReadingsSheet(model: model, preferences: preferences)
        }
        .sheet(isPresented: $mapModel.showingSteps) {
            MapStepsSheet(model: mapModel, units: preferences.units)
        }
        .alert(mapModel.routeErrorTitle, isPresented: Binding(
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
    /// selected vehicle, or asks for one before any has been chosen.
    private var vehicleMenu: some View {
        Button {
            showingVehiclePicker = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "car.fill")
                Text(model.carName ?? "Choose your car")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.bold))
            }
            .foregroundStyle(DriveTheme.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .retroMapChip()
        }
        .accessibilityLabel("Vehicle")
        .accessibilityValue(model.carName ?? "Choose your car")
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
            .retroMapChip()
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
                        shape.fill(Color(red: 0.02, green: 0.045, blue: 0.04).opacity(0.88))
                    }
                    .overlay(shape.strokeBorder(DriveTheme.accent.opacity(0.55), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 3)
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
        .retroMapCard(cornerRadius: 14)
    }

    private var locationCardText: String {
        switch sensors.locationAccess {
        case .notAsked:
            return "Beckify Map centers on you, reads GPS speed for the telemetry below, and routes from where you are. Searching and routing ask Apple Maps, which receives your location; for weather, the app sends only your location rounded to 0.01° to Open-Meteo. Beckify's own servers get neither."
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
        .retroMapCard(cornerRadius: 12)
    }

    // MARK: Route planning

    private var routePanel: some View {
        let insights = mapModel.routeInsights
        return VStack(alignment: .leading, spacing: 10) {
            if !model.carIsChosen {
                Button { showingVehiclePicker = true } label: {
                    Label("Choose your car to see which route uses the least", systemImage: "car.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DriveTheme.accent)
                        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                }
            }
            ForEach(mapModel.routes) { route in
                let insight = insights.first { $0.id == route.id }
                Button {
                    mapModel.select(route)
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            if let insight, insight.isMostEfficient || insight.isFastest {
                                routeBadges(insight)
                            }
                            Text(route.summary)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(DriveTheme.text)
                                .lineLimit(1)
                            Text(routeDetail(route))
                                .font(.caption)
                                .foregroundStyle(DriveTheme.muted)
                            if let insight, let use = insight.useText(units: preferences.units) {
                                Text([use, preferences.costText(insight, units: preferences.units)]
                                    .compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(DriveTheme.accent)
                                    .monospacedDigit()
                            }
                            if let check = insight?.check {
                                tripCheckLabel(check)
                                if route.id == mapModel.selectedRouteID, let advice = check.advice(units: preferences.units) {
                                    Text(advice).font(.caption).foregroundStyle(DriveTheme.muted)
                                }
                            }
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
            if let summary = model.learnedSummary {
                Text(summary).font(.caption).foregroundStyle(DriveTheme.muted)
            }
            if let hint = mapModel.tripCheckHint {
                Text(hint).font(.caption).foregroundStyle(DriveTheme.muted)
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
        .retroMapCard(cornerRadius: 14)
    }

    /// The words carry the answer; the color and symbol only repeat it.
    private func tripCheckLabel(_ check: TripCheck.Result) -> some View {
        let (symbol, color): (String, Color) = switch check.answer {
        case .yes: ("checkmark.circle", DriveTheme.accent)
        case .tight: ("exclamationmark.triangle", .yellow)
        case .no: ("xmark.octagon", .red)
        }
        return Label(check.text(units: preferences.units), systemImage: symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .monospacedDigit()
    }

    private func routeBadges(_ insight: RouteEfficiency.Insight) -> some View {
        HStack(spacing: 10) {
            if insight.isMostEfficient {
                Label("Most efficient", systemImage: "leaf.fill")
                    .foregroundStyle(DriveTheme.accent)
            }
            if insight.isFastest {
                Label("Fastest", systemImage: "bolt.fill")
                    .foregroundStyle(DriveTheme.muted)
            }
        }
        .font(.caption2.weight(.bold))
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
                    Image(systemName: (mapModel.engine?.nextManeuver ?? .arrive).symbolName)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(DriveTheme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        if let distance = mapModel.engine?.distanceToNextManeuverMeters {
                            retroDistance(distance)
                        }
                        Text(step.instructions)
                            .font(.subheadline)
                            .foregroundStyle(DriveTheme.text)
                            .lineLimit(2)
                    }
                }
            }
            if let check = mapModel.tripCheck {
                tripCheckLabel(check)
                if let advice = check.advice(units: preferences.units) {
                    Text(advice).font(.caption).foregroundStyle(DriveTheme.muted)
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
        .retroMapCard(cornerRadius: 14)
    }

    /// Distance-to-turn in the app's seven-segment CRT digits, the unit
    /// as a plain label beside them.
    private func retroDistance(_ meters: Double) -> some View {
        let parts = distanceText(meters).split(separator: " ", maxSplits: 1)
        let number = parts.first.map(String.init) ?? ""
        let unit = parts.count > 1 ? String(parts[1]) : ""
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            RetroDigits(text: number, height: 22, color: DriveTheme.accent)
            if !unit.isEmpty {
                Text(unit)
                    .font(.headline)
                    .foregroundStyle(DriveTheme.muted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Distance to turn")
        .accessibilityValue(distanceText(meters))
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
        .retroMapCard(cornerRadius: 14)
    }
}
