import BeckifyMath
import SwiftUI

/// Phone-first dashboard (rebuild follow-up #1, Dec 20, 2026): what the
/// Drive tab shows while no OBD adapter is live. The tiles are the same
/// `DriveCarPlayTiles.makePhoneFirst` set CarPlay publishes — GPS speed
/// hero, diminishing return, pace, trip, G, heading, grade, altitude,
/// best range speed — built from the phone's own sensors, so the tab is a
/// complete dashboard in any car, with or without an adapter.
///
/// A tile exists only when its signal exists; there are no placeholder
/// OBD cards (the old no-adapter screen led with a Power hero reading
/// "Needs HV current"). When an adapter goes live, the established card
/// dashboard takes over and the OBD layer comes with it.
struct PhoneFirstDashboardView: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var sensors: PhoneSensorStore
    let units: DriveUnitPreference

    var body: some View {
        let tiles = DriveCarPlayTiles.makePhoneFirst(CarPlayCopySource.tileInputs(from: model), units: units)
        if tiles.isEmpty {
            emptyState
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if let hero = tiles.first {
                    PhoneFirstTileCard(tile: hero, hero: true)
                }
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                    spacing: 12
                ) {
                    ForEach(Array(tiles.dropFirst())) { tile in
                        PhoneFirstTileCard(tile: tile, hero: false)
                    }
                }
                Text("From your phone — GPS and motion. An OBD adapter is optional; it adds engine and battery readings when connected.")
                    .font(.footnote)
                    .foregroundStyle(DriveTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }

    /// No phone signals yet either (location off or no fix): explain what
    /// the phone-first dashboard needs instead of showing dead gauges.
    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Drive runs on your phone", systemImage: "location.fill")
                .font(.headline)
                .foregroundStyle(DriveTheme.text)
            Text(emptyMessage)
                .font(.subheadline)
                .foregroundStyle(DriveTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(DriveTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DriveTheme.stroke, lineWidth: 1))
    }

    private var emptyMessage: String {
        switch sensors.locationAccess {
        case .denied:
            return "Location is off for Beckify, so there is no GPS speed yet. Turn location on and this screen fills with GPS speed, trip, grade and G — no adapter needed. An OBD adapter stays optional."
        case .notAsked:
            return "Allow location and this screen fills with GPS speed, trip, grade and G from the phone itself. An OBD adapter is optional — it only adds engine and battery readings."
        default:
            return "Waiting for a GPS fix. GPS speed, trip, grade and G will appear here as soon as the phone sees the sky. An OBD adapter is optional."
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
                    .lineLimit(1)
                if tile.isEstimate {
                    Text("EST.")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(DriveTheme.warning)
                }
                Spacer(minLength: 0)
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
                    .lineLimit(1)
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
