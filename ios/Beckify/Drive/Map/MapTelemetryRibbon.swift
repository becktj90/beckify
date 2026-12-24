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
struct MapTelemetryRibbon: View {
    @ObservedObject var model: DashboardModel
    let units: DriveUnitPreference

    var body: some View {
        HStack(spacing: 0) {
            speedCell
            ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                Divider().frame(height: 34)
                cell
            }
        }
        .padding(.vertical, 10)
        .retroMapCard(cornerRadius: 14)
        .accessibilityElement(children: .contain)
    }

    // MARK: Cells

    private var speedCell: some View {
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
            if let caption {
                Text(caption)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(DriveTheme.accent)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .opacity(isStale ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(caption.map { "\(value) \(unit), \($0)" } ?? "\(value) \(unit)")
    }
}
