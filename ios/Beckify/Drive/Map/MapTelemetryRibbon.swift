import BeckifyMath
import SwiftUI

/// Live vehicle telemetry over the phone map: the readings the Drive
/// pipeline already produces, at the phone's native rate — no CarPlay
/// category cap applies here.
///
/// Which cells appear is driven by the connection, not the badge. With
/// an OBD adapter live, an EV shows power, torque, and charge, and a
/// fuel car shows RPM — each value present only when the car actually
/// exposes that signal, dimmed when stale, exactly like the dashboard
/// cards. With no adapter, every vehicle falls back to GPS-only
/// readings: speed plus GPS trip telemetry.
///
/// Once the driver chooses readings, theirs show instead. Tap to choose.
struct MapTelemetryRibbon: View {
    @ObservedObject var model: DashboardModel
    let units: DriveUnitPreference
    var readings = MapReadings()
    var choose: () -> Void = {}

    private static let columns = 4

    var body: some View {
        let shown: [MapTelemetryCell] = [speedCell] + (chosenCells ?? cells)
        VStack(spacing: 8) {
            ForEach(Array(stride(from: 0, to: shown.count, by: Self.columns)), id: \.self) { start in
                HStack(spacing: 0) {
                    ForEach(start..<min(start + Self.columns, shown.count), id: \.self) { index in
                        if index > start { Divider().frame(height: 34) }
                        shown[index]
                    }
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .overlay(alignment: .topTrailing) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(DriveTheme.muted)
                .padding(6)
                .accessibilityHidden(true)
        }
        .retroMapCard(cornerRadius: 14)
        .contentShape(Rectangle())
        .onTapGesture(perform: choose)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("drive.mapReadings")
        .accessibilityAction(named: "Choose readings", choose)
    }

    // MARK: Chosen readings

    private var chosenCells: [MapTelemetryCell]? {
        guard readings.chosen != nil else { return nil }
        return readings.tiles(CarPlayCopySource.tileInputs(from: model), units: units)?.map { tile in
            let hasValue = tile.gauge != nil
            return MapTelemetryCell(
                label: tile.title, value: tile.value, unit: tile.unit,
                caption: hasValue && !tile.note.isEmpty ? tile.note : nil,
                isStale: hasValue && isStale(tile.kind)
            )
        }
    }

    /// Dimmed when the car has stopped sending the signal behind it, like the
    /// dashboard. The phone's own readings disappear instead.
    private func isStale(_ kind: DriveCarPlayTile.Kind) -> Bool {
        let signal: OBDReading
        switch kind {
        case .charge, .range, .weatherRange:
            signal = model.layout == .powertrain ? .fuelLevelPercent : .displayedSocPercent
        case .power, .flow: signal = .hvCurrentAmps
        case .packTemp: signal = .packTempC
        case .rpm: signal = .rpm
        case .coolant: signal = .coolantC
        case .fuel: signal = .fuelLevelPercent
        case .moduleVolts: signal = .moduleVolts
        case .ambient: signal = .ambientC
        default: return false
        }
        return model.value(signal).freshness != .live
    }

    // MARK: Cells

    private var speedCell: MapTelemetryCell {
        let hero = model.heroSpeed
        return MapTelemetryCell(
            label: "Speed",
            value: hero.map { String(format: "%.0f", units.speed(fromKph: $0.kph)) } ?? "—",
            unit: units.speed.label,
            caption: hero?.source.rawValue,
            isStale: hero.map { $0.freshness != .live } ?? false,
            retroDigits: true
        )
    }

    private var cells: [MapTelemetryCell] {
        // No adapter: GPS-only readings for every vehicle.
        guard model.isLive else {
            return [distanceCell, durationCell, maxSpeedCell]
        }
        switch model.layout {
        case .ev, .evStandard:
            return [powerCell, torqueCell, chargeCell]
        case .powertrain:
            return [rpmCell, distanceCell, durationCell]
        }
    }

    private var powerCell: MapTelemetryCell {
        let value = model.powerKW
        let current = model.value(.hvCurrentAmps)
        return MapTelemetryCell(
            label: "Power",
            value: value.map { String(format: "%.0f", units.power.convert(kilowatts: $0)) } ?? "—",
            unit: units.power.label,
            caption: (value ?? 0) < -0.5 ? "Regen" : nil,
            isStale: value != nil && current.freshness != .live
        )
    }

    private var torqueCell: MapTelemetryCell {
        let value = model.torqueNm
        let current = model.value(.hvCurrentAmps)
        let speed = model.value(.speedKph)
        let stale = value != nil && (current.freshness != .live || speed.freshness != .live)
        return MapTelemetryCell(
            label: "Torque",
            value: value.map { String(format: "%.0f", units.torque.convert(newtonMeters: $0)) } ?? "—",
            unit: units.torque.label,
            caption: nil,
            isStale: stale
        )
    }

    private var chargeCell: MapTelemetryCell {
        let soc = model.value(.displayedSocPercent)
        // planningRangeMiles is miles; show it in the driver's distance unit.
        let rangeCaption = model.planningRangeMiles.map { miles -> String in
            let shown = units.speed == .mph ? miles : miles * DriveUnitPreference.kmPerMile
            return "≈\(String(format: "%.0f", shown)) \(units.distanceLabel) range"
        }
        return MapTelemetryCell(
            label: "Charge",
            value: soc.value.map { String(format: "%.0f", $0) } ?? "—",
            unit: "%",
            caption: rangeCaption,
            isStale: soc.freshness != .live && soc.value != nil
        )
    }

    private var rpmCell: MapTelemetryCell {
        let rpm = model.value(.rpm)
        return MapTelemetryCell(
            label: "RPM",
            value: rpm.value.map { String(format: "%.0f", $0) } ?? "—",
            unit: "rpm",
            caption: nil,
            isStale: rpm.freshness != .live && rpm.value != nil
        )
    }

    private var distanceCell: MapTelemetryCell {
        MapTelemetryCell(
            label: "Trip",
            value: String(format: "%.1f", units.distance(fromKilometers: model.trip.distanceKilometers)),
            unit: units.distanceLabel,
            caption: nil,
            isStale: false
        )
    }

    private var durationCell: MapTelemetryCell {
        let seconds = model.trip.duration(now: model.now) ?? 0
        let minutes = Int(seconds) / 60
        return MapTelemetryCell(
            label: "Time",
            value: minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m",
            unit: "",
            caption: nil,
            isStale: false
        )
    }

    private var maxSpeedCell: MapTelemetryCell {
        MapTelemetryCell(
            label: "Max",
            value: model.trip.maxSpeedKph.map { String(format: "%.0f", units.speed(fromKph: $0)) } ?? "—",
            unit: units.speed.label,
            caption: nil,
            isStale: false
        )
    }
}

/// One ribbon readout: big value, unit, small label, optional caption.
/// The hero readout (speed) renders in the app's seven-segment CRT
/// digits; the rest use a monospaced cut of the system font.
struct MapTelemetryCell: View {
    let label: String
    let value: String
    let unit: String
    let caption: String?
    let isStale: Bool
    var retroDigits = false

    var body: some View {
        VStack(spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if retroDigits {
                    RetroDigits(text: value, height: 20, color: DriveTheme.accent)
                } else {
                    Text(value)
                        .font(.system(size: 21, weight: .semibold, design: .monospaced))
                        .foregroundStyle(DriveTheme.text)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(DriveTheme.muted)
                }
            }
            Text(label.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle(DriveTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let caption {
                Text(caption)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(DriveTheme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity)
        .opacity(isStale ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(caption.map { "\(value) \(unit), \($0)" } ?? "\(value) \(unit)")
    }
}
