/// The CarPlay "Car" tab: which rows to show at each step of choosing a car.
///
/// CarPlay limits how many rows a list may hold (often 12) and how many
/// screens an app may stack, so the tab changes its rows in place and splits
/// long lists into pages. Every vehicle stays reachable within the limit.
public enum CarPlayVehiclePicker {
    public enum Step: Hashable, Sendable {
        case home
        case makes(page: Int)
        case models(make: String, page: Int)
    }

    public enum Action: Equatable, Sendable {
        case open(Step)
        case choose(VehicleSelection)
    }

    public struct Row: Equatable, Sendable {
        public let title: String
        public let detail: String
        /// SF Symbol, or empty for none.
        public let symbol: String
        /// Nil for a row that only informs.
        public let action: Action?
        public let isCurrent: Bool

        init(_ title: String, _ detail: String = "", symbol: String = "", action: Action?, isCurrent: Bool = false) {
            self.title = title
            self.detail = detail
            self.symbol = symbol
            self.action = action
            self.isCurrent = isCurrent
        }
    }

    /// Room for a way back, one choice and a way on.
    private static let minimumLimit = 3
    public static let recentsKept = 4

    public static func rows(_ step: Step, current: VehicleSelection?, assumed: String? = nil, recents: [VehicleSelection], limit: Int) -> [Row] {
        let limit = max(minimumLimit, limit)
        switch step {
        case .home:
            let car = current.map { Row($0.displayName, $0.detailLine, symbol: "car.fill", action: nil, isCurrent: true) }
                ?? assumed.map { Row($0, "Assumed until you choose your car", symbol: "car", action: nil) }
                ?? Row("No car chosen", "Choose yours for the right range and economy", symbol: "car", action: nil)
            let choose = Row("Choose a car", "By make and model", symbol: "list.bullet", action: .open(.makes(page: 0)))
            let recent = recents.filter { $0 != current }.prefix(limit - 2).map {
                Row($0.displayName, $0.detailLine, symbol: "clock.arrow.circlepath", action: .choose($0))
            }
            return [car, choose] + recent
        case .makes(let page):
            let choices = VehicleCatalog.makes.map { make in
                Row(make, VehicleCatalog.vehicles(make: make).map(\.model).joined(separator: ", "),
                    action: .open(.models(make: make, page: 0)),
                    isCurrent: catalogVehicle(current)?.make == make)
            }
            return paged(choices, page: page, limit: limit, back: .home) { .makes(page: $0) }
        case .models(let make, let page):
            let choices = VehicleCatalog.vehicles(make: make).map { vehicle in
                Row(vehicle.model, "\(vehicle.years) · \(vehicle.powertrain.title)",
                    action: .choose(.catalog(id: vehicle.id)),
                    isCurrent: current == .catalog(id: vehicle.id))
            }
            return paged(choices, page: page, limit: limit, back: .makes(page: Self.page(ofMake: make, limit: limit))) {
                .models(make: make, page: $0)
            }
        }
    }

    /// The makes page that lists `make`, so Back returns to where it was tapped.
    public static func page(ofMake make: String, limit: Int) -> Int {
        (VehicleCatalog.makes.firstIndex(of: make) ?? 0) / perPage(max(minimumLimit, limit))
    }

    /// Newest first, no repeats. A custom car is replaced when it is edited:
    /// the app keeps one, and matches it by kind, not by its figures.
    public static func recents(_ recents: [VehicleSelection], adding selection: VehicleSelection) -> [VehicleSelection] {
        let others = recents.filter { old in
            if case .custom = old, case .custom = selection { return false }
            return old != selection
        }
        return Array(([selection] + others).prefix(recentsKept))
    }

    private static func catalogVehicle(_ selection: VehicleSelection?) -> CatalogVehicle? {
        guard case .catalog(let id)? = selection else { return nil }
        return VehicleCatalog.vehicle(id: id)
    }

    /// Two rows are kept for "Back" and "More".
    private static func perPage(_ limit: Int) -> Int { limit - 2 }

    private static func paged(_ choices: [Row], page: Int, limit: Int, back: Step, step: (Int) -> Step) -> [Row] {
        let size = perPage(limit)
        let last = max(0, (choices.count - 1) / size)
        let page = min(max(0, page), last)
        let shown = choices.dropFirst(page * size).prefix(size)
        let previous = Row("Back", symbol: "chevron.left", action: .open(page > 0 ? step(page - 1) : back))
        let next = page < last ? [Row("More", symbol: "chevron.right", action: .open(step(page + 1)))] : []
        return [previous] + shown + next
    }
}
