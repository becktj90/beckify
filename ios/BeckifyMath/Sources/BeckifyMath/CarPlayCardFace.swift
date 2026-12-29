import Foundation

/// What one CarPlay gauge card says. A driver has about a second, so a card
/// is a short label, one big reading, and either a level bar or a few words.
public struct CarPlayCardFace: Equatable, Sendable {
    public enum Footer: Equatable, Sendable {
        /// Fills from the left, 0…1.
        case level(Double)
        /// Fills from the middle, −1…1 (regen left, drive right).
        case balance(Double)
        case words(String)
        case nothing
    }

    public let label: String
    public let value: String
    /// Unit under the number, with "est." when the reading is an estimate.
    public let unit: String
    public let footer: Footer

    public init(_ tile: DriveCarPlayTile) {
        label = Self.shortLabels[tile.kind] ?? tile.title
        value = tile.value
        if tile.kind == .weatherRange && tile.value == DriveCarPlayTiles.missing {
            unit = ""
            footer = .words(tile.note)
            return
        }
        unit = [tile.unit, tile.isEstimate ? "est." : ""].filter { !$0.isEmpty }.joined(separator: " ")
        footer = Self.footer(tile)
    }

    /// Only titles too long to draw large.
    private static let shortLabels: [DriveCarPlayTile.Kind: String] = [
        .diminishingReturn: "+10 saves",
        .weatherRange: "In weather",
        .bestRangeSpeed: "Best speed",
        .skill: "Score",
    ]

    private static func footer(_ tile: DriveCarPlayTile) -> Footer {
        switch tile.kind {
        case .diminishingReturn, .pace:
            // "Saved per 100 mi at +10 mph" and "Per 100 mi" → "per 100 mi".
            let words = tile.note.lowercased().split(separator: " ")
            guard let per = words.firstIndex(of: "per"), words.count >= per + 3 else { return .nothing }
            return .words(words[per..<(per + 3)].joined(separator: " "))
        case .cabinAir, .heading, .zeroToSixty:
            return tile.note.isEmpty ? .nothing : .words(tile.note)
        default:
            break
        }
        switch tile.gauge {
        case .ring(let fraction)?, .arc(let fraction)?, .bar(let fraction)?:
            return .level(fraction.isFinite ? min(max(fraction, 0), 1) : 0)
        case .bipolar(let fraction)?:
            return .balance(fraction.isFinite ? min(max(fraction, -1), 1) : 0)
        case .symbol?, nil:
            return .nothing
        }
    }

    // MARK: Order

    /// Needed while driving first, nice to know after. The last two come and
    /// go during a drive, so at the end they never move another card.
    private static let order: [DriveCarPlayTile.Kind] = [
        .speed, .charge, .fuel, .range, .power, .rpm, .efficiency,
        .weatherRange, .packTemp, .coolant, .cabinAir, .trip, .flow,
        .bestRangeSpeed, .pace, .heading, .grade, .altitude,
        .ambient, .moduleVolts, .skill, .gForce,
        .diminishingReturn, .zeroToSixty,
    ]

    public static func driverOrder(_ tiles: [DriveCarPlayTile]) -> [DriveCarPlayTile] {
        order.flatMap { kind in tiles.filter { $0.kind == kind } }
    }
}
