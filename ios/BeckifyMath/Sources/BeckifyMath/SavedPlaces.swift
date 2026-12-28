import Foundation

/// Places the driver saved on purpose: Home, Work and a few others.
public struct SavedPlaces: Codable, Equatable, Sendable {
    public enum Slot: String, CaseIterable, Sendable {
        case home = "Home"
        case work = "Work"
    }

    public static let othersKept = 5

    public private(set) var home: MapDestination?
    public private(set) var work: MapDestination?
    /// Newest first.
    public private(set) var others: [MapDestination] = []

    public init() {}

    public var all: [MapDestination] { [home, work].compactMap { $0 } + others }

    public subscript(slot: Slot) -> MapDestination? {
        switch slot {
        case .home: return home
        case .work: return work
        }
    }

    public mutating func set(_ place: MapDestination, as slot: Slot) {
        store(MapDestination(
            name: slot.rawValue, address: place.address.isEmpty ? place.name : place.address,
            latitude: place.latitude, longitude: place.longitude
        ), in: slot)
    }

    public mutating func remove(_ slot: Slot) { store(nil, in: slot) }

    private mutating func store(_ place: MapDestination?, in slot: Slot) {
        switch slot {
        case .home: home = place
        case .work: work = place
        }
    }

    public mutating func add(_ place: MapDestination) {
        others = Array(([place] + others.filter { !$0.isSamePlace(as: place) }).prefix(Self.othersKept))
    }

    public mutating func remove(_ place: MapDestination) {
        others.removeAll { $0.isSamePlace(as: place) }
    }

    public func contains(_ place: MapDestination) -> Bool {
        all.contains { $0.isSamePlace(as: place) }
    }
}

/// What the driver meant by the words heard in the car.
public enum SpokenPlace: Equatable, Sendable {
    case nothing
    /// A place already saved.
    case place(MapDestination)
    /// Home or Work, before it was set.
    case notSet(SavedPlaces.Slot)
    case search(String)

    /// Longest first, so "take me to" goes before "take me".
    private static let openings = [
        "please", "can you", "i want to go to", "i need to go to", "get directions to", "give me directions to",
        "directions to", "navigate to", "navigate", "drive me to", "drive to", "drive me", "take me to", "take me",
        "bring me to", "get me to", "head to", "route to", "search for", "go to",
    ].sorted { $0.count > $1.count }

    private static let homeWords: Set = ["home", "go home", "my home", "my house"]
    private static let workWords: Set = ["work", "my work", "my office", "the office"]

    public static func interpret(_ heard: String, saved: SavedPlaces) -> SpokenPlace {
        let edges = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,?!"))
        var words = heard.trimmingCharacters(in: edges)
        while let opening = openings.first(where: { words.lowercased() == $0 || words.lowercased().hasPrefix($0 + " ") }) {
            words = String(words.dropFirst(opening.count)).trimmingCharacters(in: edges)
        }
        guard !words.isEmpty else { return .nothing }
        let key = plain(words)
        if homeWords.contains(key) { return saved.home.map { .place($0) } ?? .notSet(.home) }
        if workWords.contains(key) { return saved.work.map { .place($0) } ?? .notSet(.work) }
        if let match = saved.others.first(where: { plain($0.name) == key }) { return .place(match) }
        return .search(words)
    }

    /// Speech and maps write apostrophes differently.
    private static func plain(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " }
    }

    /// People pause inside an address, so a short silence is not the end.
    public static func isFinished(elapsed: TimeInterval, sinceLastWord: TimeInterval?) -> Bool {
        guard elapsed < 15 else { return true }
        guard let sinceLastWord else { return elapsed >= 7 }
        return sinceLastWord >= 1.8
    }
}
