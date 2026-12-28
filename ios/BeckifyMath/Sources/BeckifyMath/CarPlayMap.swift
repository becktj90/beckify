import Foundation

/// A place to drive to.
public struct MapDestination: Codable, Hashable, Sendable {
    public let name: String
    public let address: String
    public let latitude: Double
    public let longitude: Double

    public init(name: String, address: String, latitude: Double, longitude: Double) {
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
    }

    public var coordinate: NavCoordinate { NavCoordinate(latitude: latitude, longitude: longitude) }

    /// Opens Apple Maps with driving directions from the current location.
    public var directionsURL: URL? {
        URL(string: String(format: "maps://?daddr=%.6f,%.6f&dirflg=d", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude))
    }

    /// The same, going through `point`, so Apple Maps takes the chosen route
    /// rather than its own pick. Maps treats the point as a stop. This link
    /// form needs iOS 18.4.
    public func directionsURL(via point: NavCoordinate) -> URL? {
        URL(string: String(
            format: "https://maps.apple.com/directions?destination=%.6f,%.6f&waypoint=%.6f,%.6f&mode=driving",
            locale: Locale(identifier: "en_US_POSIX"), latitude, longitude, point.latitude, point.longitude
        ))
    }

    /// Searching for a place twice can return slightly different coordinates.
    func isSamePlace(as other: MapDestination) -> Bool {
        name == other.name && NavGeometry.distanceMeters(from: coordinate, to: other.coordinate) < 50
    }
}

/// What the CarPlay Map tab shows.
///
/// Driving-task apps may not draw their own map on the car's screen. They may
/// show Apple's map with pins, so each pin is a place to go to: with Beckify's
/// own directions (see `CarPlayGuidance`), or handed to Apple Maps.
public enum CarPlayMap {
    /// What a button on an opened pin does. CarPlay finds a tapped button by
    /// the one it drew, so the screen keeps one button per action across
    /// refreshes; a new one each time left the open card's buttons dead.
    public enum Button: Hashable, Sendable {
        case go(MapDestination, routeID: Int?)
        case compare(MapDestination)
        case appleMaps(MapDestination, via: NavCoordinate?)
        case end
        case speak
    }

    public struct Pin: Equatable, Sendable {
        public let title: String
        public let subtitle: String
        public let coordinate: NavCoordinate
        /// Nil for the car itself, which has nothing to open.
        public let destination: MapDestination?
        /// Set when this pin is one route of several to the destination.
        public var via: NavCoordinate?
        /// Whether to offer finding and comparing routes to this place.
        public var offersComparison = false
        public var note = ""
        /// The route this pin starts, when it is one of several.
        public var routeID: Int?
        /// Opens the microphone, to say where to go.
        public var speaks = false
        /// Set while Beckify is giving directions to this place.
        public var isGuided = false

        /// At most two, the first one prominent. `canCompare` is whether this
        /// iOS can hand Apple Maps a chosen route.
        public func buttons(canCompare: Bool) -> [Button] {
            if speaks { return [.speak] }
            guard let destination else { return [] }
            if isGuided { return [.end, .appleMaps(destination, via: nil)] }
            return [.go(destination, routeID: routeID),
                    offersComparison && canCompare ? .compare(destination) : .appleMaps(destination, via: via)]
        }
    }

    public struct RouteChoice: Equatable, Sendable {
        public let name: String
        public let detail: String
        public let isFastest: Bool
        public let isMostEfficient: Bool
        public let pin: NavCoordinate
        /// Nil for the route Apple Maps would take anyway.
        public let via: NavCoordinate?
        public let note: String
        public let routeID: Int?

        public init(name: String, detail: String, isFastest: Bool, isMostEfficient: Bool, pin: NavCoordinate, via: NavCoordinate?, note: String = "", routeID: Int? = nil) {
            self.routeID = routeID
            self.note = note
            self.name = name
            self.detail = detail
            self.isFastest = isFastest
            self.isMostEfficient = isMostEfficient
            self.pin = pin
            self.via = via
        }

        public var title: String {
            switch (isFastest, isMostEfficient) {
            case (true, true): return "Fastest and most efficient"
            case (true, false): return "Fastest"
            case (false, true): return "Most efficient"
            case (false, false): return name
            }
        }

        /// Under the title there is room for about 25 characters, so the
        /// energy comes first and the road waits for the opened card.
        public static func detail(use: String?, arrival: String) -> String {
            guard let use else { return "arrive \(arrival)" }
            return "\(use) · \(arrival)"
        }

        /// The opened card: the road, unless it is the title, and the charge left.
        var summary: String {
            [isFastest || isMostEfficient ? name : "", note].filter { !$0.isEmpty }.joined(separator: "\n")
        }
    }

    /// CarPlay ignores any pins past this.
    public static let maximumPins = 12
    public static let recentsKept = 6
    /// Apple's driving-task rule for refreshing pins.
    public static let minimumInterval: TimeInterval = 60
    static let cardReadingTime: TimeInterval = 120

    /// Routes to choose between, or the current destination, then Home, Work,
    /// saying an address, other saved places and recent ones. With none, the
    /// car, so the tab still shows where you are and says how to pick a place.
    public static func pins(
        current: MapDestination?,
        recents: [MapDestination],
        routes: [RouteChoice],
        isGuiding: Bool,
        car: NavCoordinate?,
        note: String = "",
        saved: SavedPlaces = SavedPlaces(),
        canSpeak: Bool = false
    ) -> [Pin] {
        func offer(_ places: [MapDestination]) -> [Pin] {
            places.filter { place in current.map { !place.isSamePlace(as: $0) } ?? true }.map {
                Pin(title: $0.name, subtitle: $0.address, coordinate: $0.coordinate, destination: $0, offersComparison: true)
            }
        }
        var pins = offer([saved.home, saved.work].compactMap { $0 })
        if canSpeak, let car {
            pins.append(Pin(title: "Say an address", subtitle: "Or a place, or a business", coordinate: car, destination: nil, speaks: true))
        }
        pins += offer(saved.others) + offer(recents.filter { !saved.contains($0) })
        if let current {
            let plain = Pin(title: current.name, subtitle: current.address,
                            coordinate: current.coordinate, destination: current,
                            offersComparison: !isGuiding && routes.isEmpty, note: note, isGuided: isGuiding)
            // A route is worth offering when Apple Maps would not take it anyway.
            if !isGuiding, routes.contains(where: { $0.via != nil }) {
                func offer(_ choices: [RouteChoice]) -> [Pin] {
                    choices.map {
                        Pin(title: $0.title, subtitle: $0.detail, coordinate: $0.pin, destination: current, via: $0.via, note: $0.summary, routeID: $0.routeID)
                    }
                }
                // Without the route Apple Maps would pick, plain directions stand in for it.
                let direct = routes.contains { $0.via == nil } ? [] : [plain]
                pins = offer(routes.filter(\.isMostEfficient)) + direct + offer(routes.filter { !$0.isMostEfficient }) + pins
            } else {
                pins.insert(plain, at: 0)
            }
        }
        if pins.isEmpty, let car {
            pins = [Pin(title: "You are here", subtitle: "Set Home on your iPhone",
                        coordinate: car, destination: nil)]
        }
        return Array(pins.prefix(maximumPins))
    }

    /// The panel's heading. It has room for about 20 characters.
    public static func title(_ pins: [Pin], isRouting: Bool) -> String {
        if isRouting { return "Finding routes…" }
        if pins.contains(where: { $0.via != nil }) { return "Choose a route" }
        return pins.contains { $0.destination != nil || $0.speaks } ? "Where to?" : "No destination"
    }

    /// Newest first, no repeats.
    public static func recents(_ recents: [MapDestination], adding place: MapDestination) -> [MapDestination] {
        Array(([place] + recents.filter { !$0.isSamePlace(as: place) }).prefix(recentsKept))
    }

    /// The minute applies to routine refreshes. Choosing a place is the
    /// driver's own action and shows at once. A routine refresh would close
    /// the card being read, and CarPlay reports a card opening but not closing,
    /// so it waits until the driver has had time with the last one opened.
    public static func shouldPublish(since last: Date?, now: Date, placesChanged: Bool, cardOpened: Date? = nil) -> Bool {
        guard let last, !placesChanged else { return true }
        if let cardOpened, (0..<cardReadingTime).contains(now.timeIntervalSince(cardOpened)) { return false }
        let elapsed = now.timeIntervalSince(last)
        return elapsed < 0 || elapsed >= minimumInterval
    }
}
