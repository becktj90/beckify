import Combine
import CoreLocation
import SwiftUI
import BeckifyMath

struct GeoPoint: Equatable {
    var lat: Double
    var lon: Double
}

@MainActor
final class FieldPositionModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var latitude: Double?
    @Published var longitude: Double?
    @Published var altitude: Double?
    @Published var speed: Double?
    @Published var accuracy: Double?
    @Published var status = "Location is requested only in this tool, not at launch."
    @Published var denied = false
    @Published var pointA: GeoPoint?
    @Published var pointB: GeoPoint?

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    private var didRequest = false
    /// The permission prompt can be answered after this screen has closed.
    private var wantsUpdates = false

    func start() {
        wantsUpdates = true
        denied = false
        switch manager.authorizationStatus {
        case .notDetermined:
            status = "Asking for When In Use location so this tool can show coordinates."
            if !didRequest {
                didRequest = true
                manager.requestWhenInUseAuthorization()
            }
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
            status = "Updating (When In Use)"
        default:
            denied = true
            status = "Location permission denied. Coordinates stay hidden."
        }
    }

    func stop() {
        wantsUpdates = false
        manager.stopUpdatingLocation()
    }

    func markA() {
        if let lat = latitude, let lon = longitude { pointA = GeoPoint(lat: lat, lon: lon) }
    }

    func markB() {
        if let lat = latitude, let lon = longitude { pointB = GeoPoint(lat: lat, lon: lon) }
    }

    var distanceMeters: Double? {
        guard let a = pointA, let b = pointB else { return nil }
        return GeoMath.haversineMeters(lat1: a.lat, lon1: a.lon, lat2: b.lat, lon2: b.lon)
    }

    var bearingDegrees: Double? {
        guard let a = pointA, let b = pointB else { return nil }
        return GeoMath.initialBearingDegrees(lat1: a.lat, lon1: a.lon, lat2: b.lat, lon2: b.lon)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            if wantsUpdates { start() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last, loc.horizontalAccuracy >= 0 else { return }
        Task { @MainActor in
            latitude = loc.coordinate.latitude
            longitude = loc.coordinate.longitude
            altitude = loc.verticalAccuracy >= 0 ? loc.altitude : nil
            speed = (loc.speed >= 0 && loc.speedAccuracy >= 0) ? loc.speed : nil
            accuracy = loc.horizontalAccuracy
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            status = error.localizedDescription
        }
    }
}

struct FieldPositionView: View {
    @EnvironmentObject private var jobs: JobStore
    @StateObject private var model = FieldPositionModel()
    @StoredInput(.fieldPosition, "jobName", default: "Position snapshot") private var jobName
    @State private var notes = ""

    var body: some View {
        ToolScaffold(
            toolID: .fieldPosition,
            stickyAnswer: sticky,
            copyText: copyText,
            disclaimer: .sensor(extra: "Saving stores the numbers you see, not a track log.")
        ) {
            ShowWorkCard(
                toolID: .fieldPosition,
                symbolic: "d = 2R atan2(sqrt(a), sqrt(1-a))    haversine, R = 6371 km",
                substituted: distanceWork,
                meaning: "Location is requested when this tool opens, not at app launch. Field distance uses two saved points on this device."
            )
            if model.denied {
                ToolEmptyState(
                    title: "Location is off",
                    detail: "Coordinates stay hidden until When In Use location is allowed. Nothing is uploaded.",
                    systemImage: "location.slash",
                    showsSettings: true
                )
            }
            ResultCard(title: "Fix", copyText: copyText) {
                ResultRow(label: "Latitude", value: model.latitude.map { formatCoordinate($0) } ?? "—", emphasis: true)
                ResultRow(label: "Longitude", value: model.longitude.map { formatCoordinate($0) } ?? "—", emphasis: true)
                ResultRow(label: "Altitude", value: model.altitude.map { Format.meters($0) } ?? "—")
                ResultRow(label: "Speed", value: speedText)
                ResultRow(label: "H. accuracy", value: model.accuracy.map { Format.meters($0) } ?? "—")
                ResultRow(label: "Status", value: model.status)
                Text("Phone GPS right now. H. accuracy is how far off the pin might be (indoors often several meters). Not a survey.")
                    .font(Theme.TypeRole.help)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 4)
            }
            ThumbButtonRow {
                Button("Mark A") { model.markA() }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .frame(minHeight: Theme.touchTarget)
                    .accessibilityLabel("Mark point A")
                Button("Mark B") { model.markB() }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent2)
                    .frame(minHeight: Theme.touchTarget)
                    .accessibilityLabel("Mark point B")
            }
            ResultCard(title: "A → B") {
                ResultRow(label: "Point A", value: pointText(model.pointA))
                ResultRow(label: "Point B", value: pointText(model.pointB))
                ResultRow(label: "Distance", value: model.distanceMeters.map { Format.meters($0) } ?? "—", emphasis: true, tone: Theme.good)
                ResultRow(label: "Bearing", value: model.bearingDegrees.map { Format.degrees($0) } ?? "—")
                Text("Great-circle distance and initial bearing between two marks you save on this device. Not a legal property line.")
                    .font(Theme.TypeRole.help)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 4)
            }
            SaveJobBar(jobName: $jobName, notes: $notes, canSave: model.latitude != nil) { save() }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private var sticky: String? {
        guard let lat = model.latitude, let lon = model.longitude else { return nil }
        return "\(formatCoordinate(lat)), \(formatCoordinate(lon))"
    }

    private var copyText: String? { sticky }

    private var distanceWork: String? {
        guard let d = model.distanceMeters else {
            return "Mark A and B to plug two points into the haversine."
        }
        return "A → B = \(Format.meters(d))"
    }

    private var speedText: String {
        guard let s = model.speed else { return "—" }
        return "\(Format.number(s, digits: 2)) m/s  (\(Format.number(s * 2.236936, digits: 2)) mph)"
    }

    private func pointText(_ p: GeoPoint?) -> String {
        guard let p else { return "—" }
        return "\(formatCoordinate(p.lat)), \(formatCoordinate(p.lon))"
    }

    private func save() {
        var outputs: [String: String] = [
            "lat": model.latitude.map { formatCoordinate($0) } ?? "—",
            "lon": model.longitude.map { formatCoordinate($0) } ?? "—",
            "alt": model.altitude.map { Format.meters($0) } ?? "—",
            "speed": speedText,
        ]
        if let d = model.distanceMeters {
            outputs["A-B m"] = Format.meters(d)
        }
        jobs.save(SavedJob(
            name: jobName,
            toolID: .fieldPosition,
            notes: notes,
            inputs: [
                "A": pointText(model.pointA),
                "B": pointText(model.pointB),
            ],
            outputs: outputs
        ))
    }
}

// MARK: - Ground Speed & Time Savings

/// Where the speed comes from: the phone's GPS, or a slider the user drags.
enum GroundSpeedSource: String, CaseIterable, Identifiable {
    case live
    case manual

    var id: String { rawValue }

    var label: String {
        switch self {
        case .live: return "Live GPS"
        case .manual: return "Manual"
        }
    }
}

/// What the live GPS reading means right now. Only `.moving` feeds the minutes math.
enum GroundLiveStatus {
    case denied
    case waiting
    case stale
    case unavailable
    case stopped
    case slow
    case moving

    var title: String {
        switch self {
        case .denied: return "Location is off"
        case .waiting: return "Waiting for GPS fix"
        case .stale: return "GPS reading is stale"
        case .unavailable: return "GPS speed unavailable"
        case .stopped: return "Stopped"
        case .slow: return "Too slow to estimate"
        case .moving: return "Moving"
        }
    }
}

/// Reads GPS ground speed only while the tool is open. Nothing is stored or uploaded.
@MainActor
final class GroundSpeedModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    /// Valid GPS speed in m/s. Nil whenever the system reports no value.
    @Published private(set) var speedMps: Double?
    @Published private(set) var motion: GroundGPSMotion?
    @Published private(set) var horizontalAccuracy: Double?
    @Published private(set) var speedAccuracy: Double?
    /// Timestamp of the reading the values above came from.
    @Published private(set) var lastReadingAt: Date?
    @Published private(set) var denied = false
    @Published private(set) var failure: String?

    private let manager = CLLocationManager()
    private var didRequest = false
    private var wantsUpdates = false
    private var isUpdating = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        // Keep updates flowing while stopped so "Stopped" is a live reading, not a silent pause.
        manager.pausesLocationUpdatesAutomatically = false
    }

    func start() {
        wantsUpdates = true
        denied = false
        switch manager.authorizationStatus {
        case .notDetermined:
            if !didRequest {
                didRequest = true
                manager.requestWhenInUseAuthorization()
            }
        case .authorizedWhenInUse, .authorizedAlways:
            guard !isUpdating else { return }
            clearReading()
            manager.startUpdatingLocation()
            isUpdating = true
        default:
            denied = true
        }
    }

    func stop() {
        wantsUpdates = false
        manager.stopUpdatingLocation()
        isUpdating = false
        clearReading()
    }

    private func clearReading() {
        speedMps = nil
        motion = nil
        horizontalAccuracy = nil
        speedAccuracy = nil
        lastReadingAt = nil
        failure = nil
    }

    private func ingest(speed: Double, horizontalAccuracy hAcc: Double, speedAccuracy sAcc: Double, timestamp: Date) {
        guard wantsUpdates else { return }
        guard GroundSpeedMath.fixQuality(horizontalAccuracy: hAcc) != .none else {
            // No usable fix: show nothing rather than the last speed.
            clearReading()
            return
        }
        let kind = GroundSpeedMath.classifyGPSSpeed(speed)
        motion = kind
        speedMps = kind == .invalid ? nil : speed
        horizontalAccuracy = hAcc
        speedAccuracy = GroundSpeedMath.validSpeedAccuracy(sAcc)
        lastReadingAt = timestamp
        failure = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            if self.wantsUpdates { self.start() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let speed = loc.speed
        let hAcc = loc.horizontalAccuracy
        let sAcc = loc.speedAccuracy
        let stamp = loc.timestamp
        Task { @MainActor in
            self.ingest(speed: speed, horizontalAccuracy: hAcc, speedAccuracy: sAcc, timestamp: stamp)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let isDenied = (error as? CLError)?.code == .denied
        let isUnknown = (error as? CLError)?.code == .locationUnknown
        let text = error.localizedDescription
        Task { @MainActor in
            if isDenied { self.denied = true }
            // locationUnknown is transient; the next update normally follows.
            if !isUnknown { self.failure = text }
        }
    }
}

/// 270-degree arc gauge: value inside, caption below. Same look as the cellular gauges.
struct GroundArcGauge: View {
    var fill: Double
    var colors: [Color]
    var value: String
    var unit: String
    var caption: String
    var accessibility: String
    var size: CGFloat = 150
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let clamped = min(1, max(0, fill.isFinite ? fill : 0))
        let line = size * 0.08
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(Theme.border, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(135))
                Circle()
                    .trim(from: 0, to: CGFloat(clamped) * 0.75)
                    .stroke(
                        AngularGradient(colors: colors, center: .center, startAngle: .degrees(0), endAngle: .degrees(270)),
                        style: StrokeStyle(lineWidth: line, lineCap: .round)
                    )
                    .rotationEffect(.degrees(135))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: clamped)
                VStack(spacing: 2) {
                    Text(value)
                        .font(.system(size: size * 0.24, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.foreground)
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                    Text(unit)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                .padding(.horizontal, size * 0.14)
            }
            .frame(width: size, height: size)
            .accessibilityElement()
            .accessibilityLabel(accessibility)
            Text(caption)
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// Minutes per 100 versus speed. Shows where you are, where the reference is, and how flat the curve gets.
struct GroundCurvePlot: View {
    let system: GroundUnitSystem
    let speed: Double?
    let reference: Double

    var body: some View {
        Canvas { context, size in
            let plot = CGRect(
                x: 40,
                y: 10,
                width: max(1, size.width - 40 - 12),
                height: max(1, size.height - 10 - 26)
            )
            let range = system.curveRange
            let points = GroundSpeedMath.curve(range: range, count: 80)
            guard let slowest = points.first else { return }
            let yMax = slowest.minutesPer100
            let span = range.upperBound - range.lowerBound

            func px(_ v: Double) -> CGFloat {
                let c = min(max(v, range.lowerBound), range.upperBound)
                return plot.minX + CGFloat((c - range.lowerBound) / span) * plot.width
            }
            func py(_ t: Double) -> CGFloat {
                plot.maxY - CGFloat(min(max(t, 0), yMax) / yMax) * plot.height
            }

            // Grid and tick labels.
            for i in 0...4 {
                let t = yMax * Double(i) / 4
                let y = py(t)
                var line = Path()
                line.move(to: CGPoint(x: plot.minX, y: y))
                line.addLine(to: CGPoint(x: plot.maxX, y: y))
                context.stroke(line, with: .color(Theme.border), lineWidth: 1)
                context.draw(
                    Text(String(format: "%.0f", t)).font(.caption2).foregroundColor(Theme.muted),
                    at: CGPoint(x: plot.minX - 6, y: y),
                    anchor: .trailing
                )
                let v = range.lowerBound + span * Double(i) / 4
                context.draw(
                    Text(String(format: "%.0f", v)).font(.caption2).foregroundColor(Theme.muted),
                    at: CGPoint(x: px(v), y: plot.maxY + 12),
                    anchor: .center
                )
            }

            // Band between the reference and the current speed.
            if let speed, speed.isFinite, speed > 0, reference.isFinite, reference > 0 {
                let a = px(min(speed, reference))
                let b = px(max(speed, reference))
                let tint: Color = speed >= reference ? Theme.good : Theme.warn
                context.fill(
                    Path(CGRect(x: a, y: plot.minY, width: max(1, b - a), height: plot.height)),
                    with: .color(tint.opacity(0.16))
                )
            }

            // Curve.
            var curve = Path()
            for (index, point) in points.enumerated() {
                let p = CGPoint(x: px(point.speed), y: py(point.minutesPer100))
                if index == 0 { curve.move(to: p) } else { curve.addLine(to: p) }
            }
            context.stroke(curve, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

            // Reference marker.
            if reference.isFinite, reference > 0 {
                let x = px(reference)
                var dash = Path()
                dash.move(to: CGPoint(x: x, y: plot.minY))
                dash.addLine(to: CGPoint(x: x, y: plot.maxY))
                context.stroke(dash, with: .color(Theme.accent2), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                let cr = min(max(reference, range.lowerBound), range.upperBound)
                let dot = CGRect(x: x - 4, y: py(6000 / cr) - 4, width: 8, height: 8)
                context.fill(Path(ellipseIn: dot), with: .color(Theme.accent2))
                context.draw(
                    Text("ref").font(.caption2).foregroundColor(Theme.accent2),
                    at: CGPoint(x: x, y: plot.minY + 6),
                    anchor: x > plot.midX ? .trailing : .leading
                )
            }

            // Current marker.
            if let speed, let marker = GroundSpeedMath.markerPosition(speed: speed, range: range) {
                let x = plot.minX + CGFloat(marker.x) * plot.width
                let v = range.lowerBound + marker.x * span
                let center = CGPoint(x: x, y: py(6000 / v))
                var drop = Path()
                drop.move(to: CGPoint(x: x, y: center.y))
                drop.addLine(to: CGPoint(x: x, y: plot.maxY))
                context.stroke(drop, with: .color(Theme.foreground.opacity(0.5)), lineWidth: 1)
                let ring = CGRect(x: center.x - 7, y: center.y - 7, width: 14, height: 14)
                context.fill(Path(ellipseIn: ring), with: .color(Theme.surface))
                context.stroke(Path(ellipseIn: ring), with: .color(Theme.foreground), lineWidth: 2)
                context.fill(Path(ellipseIn: ring.insetBy(dx: 3.5, dy: 3.5)), with: .color(Theme.foreground))
            }
        }
        .frame(height: 220)
        .accessibilityElement()
        .accessibilityLabel(accessibility)
    }

    private var accessibility: String {
        let unit = system.speedLabel
        var text = "Curve of minutes per 100 \(system.distanceLabel) against speed in \(unit). It flattens as speed rises."
        text += " Reference \(String(format: "%.0f", reference)) \(unit)."
        if let speed, let per100 = GroundSpeedMath.minutesPer100(speed: speed) {
            text += " Current \(String(format: "%.0f", speed)) \(unit), \(String(format: "%.1f", per100)) minutes."
        } else {
            text += " No current speed."
        }
        return text
    }
}

/// Horizontally scrolling preset chips. The selected value is highlighted.
struct GroundChipRow: View {
    let values: [Double]
    let selected: Double?
    let label: (Double) -> String
    let onSelect: (Double) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(values, id: \.self) { value in
                    chip(value)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(_ value: Double) -> some View {
        let isSelected = selected == value
        return Button {
            onSelect(value)
        } label: {
            Text(label(value))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(isSelected ? Color.white : Theme.foreground)
                .padding(.horizontal, 14)
                .frame(minHeight: Theme.touchTarget)
                .background(isSelected ? Theme.accent : Theme.surface, in: Capsule())
                .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label(value))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct GroundSpeedView: View {
    @EnvironmentObject private var jobs: JobStore
    @StateObject private var model = GroundSpeedModel()
    @StoredInput(.groundSpeed, "source", default: "live") private var sourceRaw
    @StoredInput(.groundSpeed, "units", default: "us") private var unitsRaw
    @StoredInput(.groundSpeed, "manual", default: "65") private var manualText
    @StoredInput(.groundSpeed, "reference", default: "65") private var referenceText
    @StoredInput(.groundSpeed, "distance", default: "100") private var distanceText
    @StoredInput(.groundSpeed, "jobName", default: "Ground speed") private var jobName
    @State private var notes = ""
    @State private var now = Date()

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ToolScaffold(
            toolID: .groundSpeed,
            stickyAnswer: sticky,
            copyText: copyText,
            disclaimer: .sensor(extra: "Phone GPS speed, not a calibrated speedometer. Obey posted limits. Set this up before you drive.")
        ) {
            ShowWorkCard(
                toolID: .groundSpeed,
                symbolic: "t = 60·d / v    minutes for d miles (or km) at v mph (or km/h)\nminutes per 100 = 6000 / v\nsaved by +10 = 6000/v − 6000/(v+10)",
                substituted: work,
                meaning: "Time is proportional to 1/speed, so every extra 10 buys fewer minutes than the one before it. Speed here is the phone's GPS or your slider."
            )
            sourceCard
            if source == .live && model.denied {
                ToolEmptyState(
                    title: "Location is off",
                    detail: "Live GPS speed stays hidden until When In Use location is allowed. Nothing is uploaded. Switch to Manual to use the slider without GPS.",
                    systemImage: "location.slash",
                    showsSettings: true
                )
            }
            speedGauge
            gaugePair
            if source == .live && !model.denied { gpsCard }
            plotCard
            tripCard
            comparisonCard
            SaveJobBar(jobName: $jobName, notes: $notes, canSave: calcSpeed != nil) { save() }
        }
        .activeWhileVisible { applySource() } stop: { model.stop() }
        .onChange(of: sourceRaw) { _, _ in applySource() }
        .onReceive(ticker) { date in
            if source == .live { now = date }
        }
    }

    // MARK: State

    private var source: GroundSpeedSource { GroundSpeedSource(rawValue: sourceRaw) ?? .live }
    private var system: GroundUnitSystem { GroundUnitSystem(rawValue: unitsRaw) ?? .us }

    private var sourceBinding: Binding<GroundSpeedSource> {
        Binding(get: { source }, set: { sourceRaw = $0.rawValue })
    }

    private var systemBinding: Binding<GroundUnitSystem> {
        Binding(get: { system }, set: { changeSystem(to: $0) })
    }

    private func number(_ text: String, fallback: Double) -> Double {
        guard let value = Double(text), value.isFinite else { return fallback }
        return value
    }

    private func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        min(max(value, range.lowerBound), range.upperBound)
    }

    private var manualSpeed: Double {
        clamp(number(manualText, fallback: system.defaultManualSpeed), to: system.sliderRange)
    }

    private var referenceSpeed: Double {
        clamp(number(referenceText, fallback: system.defaultReference), to: system.sliderRange)
    }

    private var tripDistance: Double {
        clamp(number(distanceText, fallback: system.defaultTripDistance), to: 1...2000)
    }

    private var manualBinding: Binding<Double> {
        Binding(get: { manualSpeed }, set: { manualText = String($0) })
    }

    private var referenceBinding: Binding<Double> {
        Binding(get: { referenceSpeed }, set: { referenceText = String($0) })
    }

    private var distanceBinding: Binding<Double> {
        Binding(get: { tripDistance }, set: { distanceText = String($0) })
    }

    private func applySource() {
        if source == .live { model.start() } else { model.stop() }
    }

    private func changeSystem(to new: GroundUnitSystem) {
        let old = system
        guard new != old else { return }
        let converted = GroundSpeedMath.convert(manualSpeed, from: old.speedUnit, to: new.speedUnit) ?? new.defaultManualSpeed
        unitsRaw = new.rawValue
        manualText = String(clamp(converted.rounded(), to: new.sliderRange))
        referenceText = String(new.defaultReference)
        distanceText = String(new.defaultTripDistance)
    }

    private var liveStatus: GroundLiveStatus {
        if model.denied { return .denied }
        guard let at = model.lastReadingAt, let motion = model.motion else { return .waiting }
        if GroundSpeedMath.isStale(ageSeconds: max(0, now.timeIntervalSince(at))) { return .stale }
        switch motion {
        case .invalid: return .unavailable
        case .stationary: return .stopped
        case .moving:
            let mps = model.speedMps ?? 0
            return GroundSpeedMath.isEstimable(metersPerSecond: mps) ? .moving : .slow
        }
    }

    /// Speed shown on the main gauge, in the selected unit. Nil when there is nothing true to show.
    private var displaySpeed: Double? {
        switch source {
        case .manual:
            return manualSpeed
        case .live:
            switch liveStatus {
            case .moving, .slow:
                return model.speedMps.map { system.speed(fromMetersPerSecond: $0) }
            case .stopped:
                return 0
            default:
                return nil
            }
        }
    }

    /// Speed the minutes math may use. Live GPS only counts once it is fast enough to estimate.
    private var calcSpeed: Double? {
        switch source {
        case .manual:
            return manualSpeed
        case .live:
            guard liveStatus == .moving, let mps = model.speedMps else { return nil }
            return system.speed(fromMetersPerSecond: mps)
        }
    }

    private var statusText: String {
        source == .manual ? "Manual" : liveStatus.title
    }

    // MARK: Cards

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Speed source", selection: sourceBinding) {
                ForEach(GroundSpeedSource.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .frame(minHeight: Theme.touchTarget)
            .accessibilityLabel("Speed source")

            Picker("Units", selection: systemBinding) {
                ForEach(GroundUnitSystem.allCases, id: \.self) { option in
                    Text("\(option.displayName) · \(option.speedLabel)").tag(option)
                }
            }
            .pickerStyle(.segmented)
            .frame(minHeight: Theme.touchTarget)
            .accessibilityLabel("Units")

            if source == .manual {
                HStack {
                    Text("Speed")
                        .font(Theme.TypeRole.fieldLabel)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Text("\(String(format: "%.0f", manualSpeed)) \(system.speedLabel)")
                        .font(Theme.TypeRole.numericEmphasis)
                        .foregroundStyle(Theme.foreground)
                }
                Slider(value: manualBinding, in: system.sliderRange, step: 1)
                    .tint(Theme.accent)
                    .frame(minHeight: Theme.touchTarget)
                    .accessibilityLabel("Manual speed")
                    .accessibilityValue("\(String(format: "%.0f", manualSpeed)) \(system.speedLabel)")
                Stepper(value: manualBinding, in: system.sliderRange, step: 1) {
                    Text("Fine adjust")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
                .accessibilityLabel("Manual speed fine adjust")
                .accessibilityValue("\(String(format: "%.0f", manualSpeed)) \(system.speedLabel)")
            } else {
                Text("Live GPS reads your speed only while this tool is open. Nothing is stored or uploaded.")
                    .font(Theme.TypeRole.help)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private var otherUnitText: String? {
        guard let speed = displaySpeed else { return nil }
        let mps = system.metersPerSecond(fromSpeed: speed)
        let other: GroundSpeedUnit = system == .us ? .kilometersPerHour : .milesPerHour
        let a = GroundSpeedMath.convert(mps, from: .metersPerSecond, to: other) ?? 0
        let kn = GroundSpeedMath.convert(mps, from: .metersPerSecond, to: .knots) ?? 0
        return "\(String(format: "%.0f", a)) \(other.label)  ·  \(String(format: "%.1f", kn)) kn  ·  \(String(format: "%.1f", mps)) m/s"
    }

    private var speedGauge: some View {
        let value = displaySpeed.map { String(format: "%.0f", $0) } ?? "—"
        let fill = displaySpeed.map { GroundSpeedMath.speedGaugeFill(speed: $0, system: system) } ?? 0
        let caption = otherUnitText ?? statusText
        var spoken = "Ground speed unavailable. \(statusText)."
        if let speed = displaySpeed {
            spoken = "Ground speed \(String(format: "%.0f", speed)) \(system.speedLabel). \(statusText)."
        }
        return ResultCard(title: "Ground speed") {
            GroundArcGauge(
                fill: fill,
                colors: [Theme.good, Theme.warn, Theme.bad],
                value: value,
                unit: system.speedLabel,
                caption: caption,
                accessibility: spoken,
                size: 176
            )
            Text(statusText)
                .font(Theme.TypeRole.help.weight(.semibold))
                .foregroundStyle(statusTone)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
        }
    }

    private var statusTone: Color {
        if source == .manual { return Theme.muted }
        switch liveStatus {
        case .moving: return Theme.good
        case .stopped, .slow: return Theme.accent2
        case .denied, .unavailable, .stale: return Theme.bad
        case .waiting: return Theme.warn
        }
    }

    private var gaugePair: some View {
        let per100 = calcSpeed.flatMap { GroundSpeedMath.minutesPer100(speed: $0) }
        let saved = calcSpeed.flatMap { GroundSpeedMath.marginalMinutesSaved(speed: $0) }
        let percent = calcSpeed.flatMap { GroundSpeedMath.percentTimeSaved(speed: $0) }
        let per100Unit = "min / \(system.per100Label)"
        let reason = (source == .live && liveStatus == .slow) ? "too slow to estimate" : "no speed"

        let minutesValue = per100.map { String(format: "%.1f", $0) } ?? "—"
        let minutesCaption = per100.flatMap { GroundSpeedMath.formatMinutes($0) }.map { "\($0) per \(system.per100Label)" } ?? "Not estimated"
        let minutesSpoken = per100.map { "\(String(format: "%.1f", $0)) minutes per \(system.per100Label)." } ?? "Minutes per \(system.per100Label) unavailable, \(reason)."

        let step = Int(GroundSpeedMath.defaultStep)
        let savedValue = saved.map { String(format: "%.1f", $0) } ?? "—"
        var savedCaption = "Next +\(step) \(system.speedLabel) saves …"
        var savedSpoken = "Time saved by going \(step) \(system.speedLabel) faster unavailable, \(reason)."
        if let saved, let percent {
            savedCaption = "Next +\(step) \(system.speedLabel) saves \(String(format: "%.1f", saved)) min / \(system.per100Label) (\(String(format: "%.1f", percent))%)"
            savedSpoken = "Going \(step) \(system.speedLabel) faster saves \(String(format: "%.1f", saved)) minutes per \(system.per100Label), \(String(format: "%.1f", percent)) percent of travel time."
        }

        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .top)], spacing: 12) {
            GroundArcGauge(
                fill: calcSpeed.map { GroundSpeedMath.minutesGaugeFill(speed: $0, system: system) } ?? 0,
                colors: [Theme.bad, Theme.warn, Theme.good],
                value: minutesValue,
                unit: per100Unit,
                caption: minutesCaption,
                accessibility: minutesSpoken
            )
            GroundArcGauge(
                fill: calcSpeed.map { GroundSpeedMath.marginalGaugeFill(speed: $0, system: system) } ?? 0,
                colors: [Theme.accent2, Theme.accent],
                value: savedValue,
                unit: "min saved",
                caption: savedCaption,
                accessibility: savedSpoken
            )
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private var gpsCard: some View {
        let quality = GroundSpeedMath.fixQuality(horizontalAccuracy: model.horizontalAccuracy ?? -1)
        let age: String = {
            guard let at = model.lastReadingAt else { return "—" }
            return "\(String(format: "%.0f", max(0, now.timeIntervalSince(at)))) s ago"
        }()
        let speedAccuracyText: String = {
            guard let accuracy = model.speedAccuracy else { return "—" }
            return "±\(String(format: "%.1f", system.speed(fromMetersPerSecond: accuracy))) \(system.speedLabel)"
        }()
        return ResultCard(title: "GPS fix") {
            ResultRow(label: "Status", value: liveStatus.title, emphasis: true, tone: statusTone)
            ResultRow(label: "Fix", value: quality.label)
            ResultRow(label: "H. accuracy", value: model.horizontalAccuracy.map { Format.meters($0) } ?? "—")
            ResultRow(label: "Speed accuracy", value: speedAccuracyText)
            ResultRow(label: "Updated", value: age)
            if let failure = model.failure {
                ResultRow(label: "Error", value: failure, tone: Theme.bad)
            }
            Text("Phone GPS speed is smoothed and can lag a sharp stop or start. Indoors or under cover it may be missing. Below about 3 mph minutes per \(system.per100Label) is not estimated.")
                .font(Theme.TypeRole.help)
                .foregroundStyle(Theme.muted)
                .padding(.top, 4)
        }
    }

    private var plotCard: some View {
        ResultCard(title: "Diminishing returns") {
            Text("Minutes per \(system.per100Label) (up the side) against speed in \(system.speedLabel) (along the bottom). The curve flattens: each +10 buys less.")
                .font(Theme.TypeRole.help)
                .foregroundStyle(Theme.muted)
            GroundCurvePlot(system: system, speed: calcSpeed, reference: referenceSpeed)
                .padding(.top, 6)
            HStack(spacing: 14) {
                Label("You", systemImage: "circle.inset.filled")
                    .foregroundStyle(Theme.foreground)
                Label("Reference", systemImage: "line.diagonal")
                    .foregroundStyle(Theme.accent2)
            }
            .font(.caption)
            .labelStyle(.titleAndIcon)
        }
    }

    private var tripCard: some View {
        let unit = system.speedLabel
        let eta = calcSpeed.flatMap { GroundSpeedMath.tripMinutes(distance: tripDistance, speed: $0) }
        let refEta = GroundSpeedMath.tripMinutes(distance: tripDistance, speed: referenceSpeed)
        let saved = calcSpeed.flatMap { GroundSpeedMath.tripMinutesSaved(distance: tripDistance, speed: $0, reference: referenceSpeed) }
        let tone: Color = {
            guard let saved else { return Theme.foreground }
            if abs(saved) < 0.05 { return Theme.foreground }
            return saved > 0 ? Theme.good : Theme.warn
        }()
        return ResultCard(title: "Trip comparison") {
            Text("Reference speed")
                .font(Theme.TypeRole.fieldLabel)
                .foregroundStyle(Theme.muted)
            GroundChipRow(
                values: system.referencePresets,
                selected: referenceSpeed,
                label: { "\(String(format: "%.0f", $0)) \(unit)" },
                onSelect: { referenceText = String($0) }
            )
            Stepper(value: referenceBinding, in: system.sliderRange, step: 1) {
                Text("Custom: \(String(format: "%.0f", referenceSpeed)) \(unit)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.foreground)
            }
            .accessibilityLabel("Reference speed")
            .accessibilityValue("\(String(format: "%.0f", referenceSpeed)) \(unit)")

            Text("Trip distance")
                .font(Theme.TypeRole.fieldLabel)
                .foregroundStyle(Theme.muted)
                .padding(.top, 8)
            GroundChipRow(
                values: system.tripDistancePresets,
                selected: tripDistance,
                label: { "\(String(format: "%.0f", $0)) \(system.distanceLabel)" },
                onSelect: { distanceText = String($0) }
            )
            Stepper(value: distanceBinding, in: 1...2000, step: 5) {
                Text("Custom: \(String(format: "%.0f", tripDistance)) \(system.distanceLabel)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.foreground)
            }
            .accessibilityLabel("Trip distance")
            .accessibilityValue("\(String(format: "%.0f", tripDistance)) \(system.distanceLabel)")

            Divider().padding(.vertical, 6)
            ResultRow(label: "ETA at your speed", value: eta.flatMap { GroundSpeedMath.formatMinutes($0) } ?? "—", emphasis: true)
            ResultRow(label: "ETA at reference", value: refEta.flatMap { GroundSpeedMath.formatMinutes($0) } ?? "—")
            ResultRow(
                label: "Versus reference",
                value: saved.flatMap { GroundSpeedMath.savingsPhrase($0) } ?? "—",
                emphasis: true,
                tone: tone
            )
            Text("Saves means you arrive earlier than at the reference speed. Loses means later. Ignores stops, traffic, and limits.")
                .font(Theme.TypeRole.help)
                .foregroundStyle(Theme.muted)
                .padding(.top, 4)
        }
    }

    private var comparisonCard: some View {
        let rows = GroundSpeedMath.comparisonRows(system: system, tripDistance: tripDistance, reference: referenceSpeed)
        let unit = system.speedLabel
        return ResultCard(title: "Quick comparison") {
            if source == .manual {
                Text("Tap a speed to try it")
                    .font(Theme.TypeRole.fieldLabel)
                    .foregroundStyle(Theme.muted)
                GroundChipRow(
                    values: system.comparisonSpeeds,
                    selected: manualSpeed,
                    label: { "\(String(format: "%.0f", $0)) \(unit)" },
                    onSelect: { manualText = String($0) }
                )
            }
            let cellFont = Font.caption.monospacedDigit()
            Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Speed").gridColumnAlignment(.leading)
                    Text("Min / \(system.per100Label)")
                    Text("Trip")
                    Text("vs ref")
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.muted)
                Divider()
                ForEach(rows, id: \.speed) { row in
                    GridRow {
                        Text("\(String(format: "%.0f", row.speed)) \(unit)")
                            .font(cellFont.weight(.semibold))
                            .foregroundStyle(Theme.foreground)
                        Text(GroundSpeedMath.formatMinutes(row.minutesPer100) ?? "—")
                            .font(cellFont)
                            .foregroundStyle(Theme.foreground)
                        Text(GroundSpeedMath.formatMinutes(row.tripMinutes) ?? "—")
                            .font(cellFont)
                            .foregroundStyle(Theme.foreground)
                        Text(((row.savedVsReference) > 0.05 ? "+" : "") + (GroundSpeedMath.formatMinutes(row.savedVsReference) ?? "—"))
                            .font(cellFont)
                            .foregroundStyle(abs(row.savedVsReference) < 0.05 ? Theme.muted : ((row.savedVsReference) > 0 ? Theme.good : Theme.warn))
                    }
                }
                if let speed = calcSpeed,
                   let per100 = GroundSpeedMath.minutesPer100(speed: speed),
                   let trip = GroundSpeedMath.tripMinutes(distance: tripDistance, speed: speed),
                   let saved = GroundSpeedMath.tripMinutesSaved(distance: tripDistance, speed: speed, reference: referenceSpeed) {
                    Divider()
                    GridRow {
                        Text("Now \(String(format: "%.0f", speed))")
                            .font(cellFont.bold())
                            .foregroundStyle(Theme.foreground)
                        Text(GroundSpeedMath.formatMinutes(per100) ?? "—")
                            .font(cellFont)
                            .foregroundStyle(Theme.foreground)
                        Text(GroundSpeedMath.formatMinutes(trip) ?? "—")
                            .font(cellFont)
                            .foregroundStyle(Theme.foreground)
                        Text(((saved) > 0.05 ? "+" : "") + (GroundSpeedMath.formatMinutes(saved) ?? "—"))
                            .font(cellFont)
                            .foregroundStyle(abs(saved) < 0.05 ? Theme.muted : ((saved) > 0 ? Theme.good : Theme.warn))
                    }
                }
            }
            Text("Trip is \(String(format: "%.0f", tripDistance)) \(system.distanceLabel) against a \(String(format: "%.0f", referenceSpeed)) \(unit) reference. + saves time, − loses time.")
                .font(Theme.TypeRole.help)
                .foregroundStyle(Theme.muted)
                .padding(.top, 6)
        }
    }

    // MARK: Text outputs

    private var sticky: String? {
        guard let speed = calcSpeed, let per100 = GroundSpeedMath.minutesPer100(speed: speed) else { return nil }
        return "\(String(format: "%.0f", speed)) \(system.speedLabel) → \(String(format: "%.1f", per100)) min / \(system.per100Label)"
    }

    private var copyText: String? {
        guard let speed = calcSpeed,
              let per100 = GroundSpeedMath.minutesPer100(speed: speed),
              let saved = GroundSpeedMath.marginalMinutesSaved(speed: speed) else { return nil }
        let step = Int(GroundSpeedMath.defaultStep)
        return "\(String(format: "%.0f", speed)) \(system.speedLabel): \(String(format: "%.1f", per100)) min per \(system.per100Label); +\(step) saves \(String(format: "%.1f", saved)) min"
    }

    private var work: String? {
        guard let speed = calcSpeed,
              let per100 = GroundSpeedMath.minutesPer100(speed: speed),
              let faster = GroundSpeedMath.minutesPer100(speed: speed + GroundSpeedMath.defaultStep),
              let saved = GroundSpeedMath.marginalMinutesSaved(speed: speed) else {
            return "Needs a speed: drag the Manual slider, or get a moving GPS reading."
        }
        let v = String(format: "%.0f", speed)
        let v10 = String(format: "%.0f", speed + GroundSpeedMath.defaultStep)
        return "6000/\(v) = \(String(format: "%.1f", per100)) min per \(system.per100Label).  6000/\(v) − 6000/\(v10) = \(String(format: "%.1f", per100)) − \(String(format: "%.1f", faster)) = \(String(format: "%.1f", saved)) min saved by +10."
    }

    private func save() {
        guard let speed = calcSpeed else { return }
        var outputs: [String: String] = [
            "speed": "\(String(format: "%.0f", speed)) \(system.speedLabel)",
        ]
        if let per100 = GroundSpeedMath.minutesPer100(speed: speed) {
            outputs["min per \(system.per100Label)"] = String(format: "%.1f", per100)
        }
        if let saved = GroundSpeedMath.marginalMinutesSaved(speed: speed) {
            outputs["+10 saves (min)"] = String(format: "%.1f", saved)
        }
        if let eta = GroundSpeedMath.tripMinutes(distance: tripDistance, speed: speed),
           let text = GroundSpeedMath.formatMinutes(eta) {
            outputs["trip ETA"] = text
        }
        if let delta = GroundSpeedMath.tripMinutesSaved(distance: tripDistance, speed: speed, reference: referenceSpeed),
           let text = GroundSpeedMath.savingsPhrase(delta) {
            outputs["vs reference"] = text
        }
        jobs.save(SavedJob(
            name: jobName,
            toolID: .groundSpeed,
            notes: notes,
            // Raw stored-field values (same keys as the @StoredInput fields) so
            // Jobs → Open in tool restores the source, units, and numbers.
            inputs: [
                "source": source.rawValue,
                "units": system.rawValue,
                "manual": String(manualSpeed),
                "reference": String(referenceSpeed),
                "distance": String(tripDistance),
            ],
            outputs: outputs
        ))
    }
}
