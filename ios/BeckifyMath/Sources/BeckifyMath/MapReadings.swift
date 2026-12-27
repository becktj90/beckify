import Foundation

/// Which live readings the driver wants over the phone's map, in order. Speed
/// is always there, so it is not one of the choices.
///
/// The readings are the CarPlay cards' own, so both show the same number.
public struct MapReadings: Equatable, Sendable {
    public typealias Kind = DriveCarPlayTile.Kind

    /// Two rows beneath the speed is as much as leaves the road visible.
    public static let limit = 6

    /// Nil until the driver chooses: the map then picks for the car.
    public private(set) var chosen: [Kind]?

    public init() {}

    /// From `saved`. Names this version doesn't know are dropped.
    public init(saved: String?) {
        guard let saved else { return }
        var kinds: [Kind] = []
        for kind in saved.split(separator: ",").compactMap({ Kind(rawValue: String($0)) })
        where kind != .speed && !kinds.contains(kind) {
            kinds.append(kind)
        }
        chosen = Array(kinds.prefix(Self.limit))
    }

    public var saved: String? {
        chosen.map { $0.map(\.rawValue).joined(separator: ",") }
    }

    public var isFull: Bool { (chosen?.count ?? 0) >= Self.limit }

    /// What a car of this kind can report, plus what the phone measures itself.
    public static func offered(for layout: DriveLayout) -> [Kind] {
        let car: [Kind]
        switch layout {
        case .ev: car = [.charge, .range, .weatherRange, .power, .flow, .efficiency, .bestRangeSpeed, .packTemp, .moduleVolts, .ambient]
        case .evStandard: car = [.charge, .range, .efficiency, .bestRangeSpeed, .moduleVolts, .ambient]
        case .powertrain: car = [.fuel, .range, .rpm, .coolant, .moduleVolts, .ambient]
        }
        return car + [.trip, .skill, .gForce, .grade, .altitude, .heading, .pace, .diminishingReturn, .zeroToSixty]
    }

    /// Adds a reading at the end, or takes it away.
    public mutating func toggle(_ kind: Kind) {
        var kinds = chosen ?? []
        if let index = kinds.firstIndex(of: kind) {
            kinds.remove(at: index)
        } else if kind != .speed, kinds.count < Self.limit {
            kinds.append(kind)
        }
        chosen = kinds
    }

    /// `offsets` and `destination` follow SwiftUI's `onMove`.
    public mutating func move(from offsets: IndexSet, to destination: Int) {
        guard var kinds = chosen, !offsets.isEmpty, offsets.allSatisfy(kinds.indices.contains) else { return }
        let target = min(max(destination, 0), kinds.count)
        let moving = offsets.map { kinds[$0] }
        for index in offsets.sorted(by: >) { kinds.remove(at: index) }
        kinds.insert(contentsOf: moving, at: target - offsets.filter { $0 < target }.count)
        chosen = kinds
    }

    public mutating func useAutomatic() { chosen = nil }

    /// A chosen reading keeps its place as a dash while the car isn't sending it.
    public func tiles(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> [DriveCarPlayTile]? {
        chosen?.map { Self.tile($0, input, units: units) }
    }

    /// The car's screen while guiding: speed, then the driver's picks, or
    /// three the car is sending when nothing was picked.
    public func carTiles(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> [DriveCarPlayTile] {
        // One range is enough when the driver hasn't asked for both.
        let picks = tiles(input, units: units) ?? Array(Self.offered(for: input.layout)
            .filter { $0 != .weatherRange }
            .map { Self.tile($0, input, units: units) }
            .filter { $0.gauge != nil }
            .prefix(3))
        return [Self.tile(.speed, input, units: units)] + picks
    }

    public static func tile(_ kind: Kind, _ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        // These have shorter wording made for a small space.
        switch kind {
        case .diminishingReturn: return DriveCarPlayTiles.diminishingReturn(input, units: units)
        case .pace: return DriveCarPlayTiles.pace(input, units: units)
        default: return DriveCarPlayTiles.phoneFirstTile(kind, input, units: units)
        }
    }
}
