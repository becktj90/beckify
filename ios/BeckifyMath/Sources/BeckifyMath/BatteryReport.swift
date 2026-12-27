import Foundation

/// The capacity log in plain words, to read or hand to a buyer.
///
/// The car reports amp-hours. Turning those into kWh assumes the pack's nominal
/// voltage, and the share of the published size assumes the published figure
/// counts the same part of the battery, so both are estimates.
public struct BatteryReport: Equatable, Sendable {
    public let vehicle: String
    public let latest: CapacityLog.Entry
    public let first: CapacityLog.Entry
    public let days: Int
    public let estimatedKWh: Double
    public let publishedKWh: Double?
    /// Nil when unknown, or too far off for the two to be the same battery.
    public let percentOfPublished: Double?
    /// Negative when shrinking. Nil until there is a month of readings.
    public let percentPerYear: Double?

    static let believable = 30.0...115.0
    /// Readings wander by more than this from day to day.
    static let steadyPercentPerYear = 0.5

    public init?(log: CapacityLog, vehicle: String, publishedKWh: Double?, nominalVolts: Double) {
        guard let first = log.entries.first, let latest = log.entries.last else { return nil }
        self.vehicle = vehicle
        self.first = first
        self.latest = latest
        days = log.entries.count
        let kWh = latest.ampHours * nominalVolts / 1_000
        estimatedKWh = kWh
        let share = publishedKWh.flatMap { $0 > 0 ? kWh / $0 * 100 : nil }.flatMap { Self.believable.contains($0) ? $0 : nil }
        percentOfPublished = share
        self.publishedKWh = share == nil ? nil : publishedKWh
        percentPerYear = log.ampHoursPerYear.map { $0 / first.ampHours * 100 }
    }

    public var headline: String {
        percentOfPublished.map { "About \(Int($0.rounded()))% of its published size" }
            ?? "About \(Int(estimatedKWh.rounded())) kWh when full"
    }

    public var trendText: String {
        guard let percentPerYear else { return "Not enough history yet. A trend needs a month of readings." }
        guard percentPerYear <= -Self.steadyPercentPerYear else { return "Holding steady" }
        return String(format: "Losing about %.1f%% a year", -percentPerYear)
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public let label: String
        public let value: String
        public var id: String { label }
    }

    public var rows: [Row] {
        var rows = [
            Row(label: "Latest reading", value: String(format: "%.1f Ah, %@", latest.ampHours, Self.text(latest.day))),
            Row(label: "Energy when full (estimate)", value: String(format: "%.1f kWh", estimatedKWh)),
        ]
        if let publishedKWh { rows.append(Row(label: "Published size", value: String(format: "%g kWh", publishedKWh))) }
        if days > 1 {
            rows.append(Row(label: "First reading", value: String(format: "%.1f Ah, %@", first.ampHours, Self.text(first.day))))
        }
        rows.append(Row(label: "Readings", value: "\(days) day\(days == 1 ? "" : "s")"))
        return rows
    }

    public static let disclaimer = "These are estimates from a figure the car reports to an OBD adapter. "
        + "This is not a certificate, a warranty report or a manufacturer's battery test."

    public var shareText: String {
        (["Battery report: \(vehicle)", "", headline, trendText, ""]
            + rows.map { "\($0.label): \($0.value)" }
            + ["", Self.disclaimer, "Made with Beckify Drive."]).joined(separator: "\n")
    }

    /// Entries are UTC days, so they are written as UTC days.
    private static func text(_ day: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "MMM d, yyyy"
        return formatter.string(from: day)
    }
}
