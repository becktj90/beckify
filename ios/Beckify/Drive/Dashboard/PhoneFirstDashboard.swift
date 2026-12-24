import BeckifyMath
import SwiftUI

/// Phone-first dashboard (rebuild follow-up #1, Dec 20, 2026): what the
/// Drive tab shows while no OBD adapter is live. The tiles are the same
/// `DriveCarPlayTiles.makePhoneFirst` set CarPlay publishes — GPS speed
/// hero, diminishing return, pace, 0–60 timer, trip, G, heading, grade,
/// altitude, best range speed — built from the phone's own sensors, so
/// the tab is a complete dashboard in any car, with or without an adapter.
///
/// A tile exists only when its signal exists; there are no placeholder
/// OBD cards (the old no-adapter screen led with a Power hero reading
/// "Needs HV current"). When an adapter goes live, the established card
/// dashboard takes over and the OBD layer comes with it.
struct PhoneFirstDashboardView: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var sensors: PhoneSensorStore
    let units: DriveUnitPreference

    let openTrips: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicType

    private var phoneInputs: DriveCarPlayTileInputs {
        var inputs = CarPlayCopySource.tileInputs(from: model)
        // A default vehicle profile alone says nothing about the phone user's car.
        if inputs.efficiencyUsesDefaults { inputs.whPerMile = nil }
        return inputs
    }

    var body: some View {
        let inputs = phoneInputs
        let tiles = DriveCarPlayTiles.makePhoneFirst(inputs, units: units)
        let columns = dynamicType.isAccessibilitySize ? 1 : 2
        VStack(alignment: .leading, spacing: 12) {
            if inputs.speedKph == nil {
                locationStatus
            }
            if let speed = tiles.first(where: { $0.kind == .speed }) {
                PhoneFirstTileCard(tile: speed, hero: true)
            }
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns),
                spacing: 12
            ) {
                ForEach(tiles.filter { $0.kind != .speed }) { tile in
                    if tile.kind == .trip {
                        Button(action: openTrips) {
                            PhoneFirstTileCard(tile: tile, hero: false)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Review this trip and compare saved trips")
                    } else {
                        PhoneFirstTileCard(tile: tile, hero: false)
                    }
                }
            }
            if inputs.speedKph != nil {
                Text("GPS and motion come from your phone. Connect an optional OBD adapter for vehicle readings.")
                    .font(.footnote)
                    .foregroundStyle(DriveTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }

    // Default vehicle estimates and earlier trip totals can exist without a GPS fix.
    private var locationStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(sensors.locationAccess == .allowed ? "Waiting for GPS speed" : "Drive with your phone", systemImage: "location.fill")
                .font(.headline)
                .foregroundStyle(DriveTheme.text)
            Text(locationMessage)
                .font(.subheadline)
                .foregroundStyle(DriveTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            PermissionPrompt(
                access: sensors.locationAccess,
                askTitle: "Allow Location",
                ask: sensors.requestLocation,
                openSettings: sensors.openSettings
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(DriveTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DriveTheme.stroke, lineWidth: 1))
    }

    private var locationMessage: String {
        switch sensors.locationAccess {
        case .denied:
            return "Turn on Location for Beckify to see speed and record trip distance without an adapter."
        case .notAsked:
            return "Allow Location while using Beckify for speed, trip distance and grade. No adapter needed."
        case .unavailable:
            return "Location is unavailable on this device. An OBD adapter can supply speed."
        case .allowed:
            return "Speed will appear when the phone has a fresh reading. A clear view of the sky can help."
        }
    }
}

/// One phone-first tile as a dashboard card: symbol and title, the big
/// value, a slim gauge bar when the tile carries a fraction, and its note.
private struct PhoneFirstTileCard: View {
    let tile: DriveCarPlayTile
    let hero: Bool

    private var fraction: Double? {
        switch tile.gauge {
        case .ring(let value), .arc(let value), .bar(let value): return value
        case .bipolar(let value): return (value + 1) / 2
        case .symbol, nil: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: tile.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DriveTheme.accent)
                Text(tile.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DriveTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if tile.isEstimate {
                    Text("EST.")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(DriveTheme.warning)
                }
                Spacer(minLength: 0)
                if tile.kind == .trip {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(DriveTheme.accent)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(tile.value)
                    .font(.system(size: hero ? 52 : 28, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(DriveTheme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if !tile.unit.isEmpty {
                    Text(tile.unit)
                        .font(hero ? .title3 : .subheadline)
                        .foregroundStyle(DriveTheme.muted)
                }
            }
            if let fraction {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DriveTheme.track)
                        Capsule()
                            .fill(DriveTheme.accent)
                            .frame(width: geo.size.width * CGFloat(min(max(fraction, 0), 1)))
                    }
                }
                .frame(height: 4)
            }
            if !tile.note.isEmpty {
                Text(tile.note)
                    .font(.caption)
                    .foregroundStyle(DriveTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DriveTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DriveTheme.stroke, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tile.spoken)
    }
}
