import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The House Explorer ingest key from the build configuration. A build without
/// one has no key, and the whole feature stays off. Never prints its value.
public struct HouseExplorerKey: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    fileprivate let value: String

    public init?(_ raw: String?) {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("$("),
              trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }
        value = trimmed
    }

    public var description: String { "HouseExplorerKey(hidden)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}

/// One Bolt charge level and the moment the car reported it.
public struct HouseChargeReading: Equatable, Sendable {
    public let batteryPercent: Int
    public let at: Date
    /// The dashboard's planning range, an estimate.
    public let rangeMiles: Int?

    public init?(batteryPercent: Double, at: Date, rangeMiles: Double?) {
        guard (0...100).contains(batteryPercent) else { return nil }
        self.batteryPercent = Int(batteryPercent.rounded())
        self.at = at
        self.rangeMiles = rangeMiles.flatMap { (0...1_000).contains($0) ? Int($0.rounded()) : nil }
    }

    /// Nil unless this is a Bolt that has reported its displayed charge.
    public init?(profile: VehicleProfile, book: OBDReadingBook, rangeMiles: Double?) {
        guard profile.usesBoltPIDs, let sample = book.sample(.displayedSocPercent) else { return nil }
        self.init(batteryPercent: sample.value, at: sample.at, rangeMiles: rangeMiles)
    }
}

public enum HouseChargeRequest {
    public static let timeout: TimeInterval = 10
    private static let url = URL(string: "https://home.beckify.com/api/vehicles")!

    /// Everything that is sent. No location, trip, VIN or adapter detail.
    private struct Body: Encodable {
        let vehicle = "bolt"
        let batteryPct: Int
        let at: String
        let rangeMi: Int?
    }

    public static func make(_ reading: HouseChargeReading, key: HouseExplorerKey) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key.value)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(Body(
            batteryPct: reading.batteryPercent,
            at: ISO8601DateFormatter().string(from: reading.at),
            rangeMi: reading.rangeMiles
        ))
        return request
    }
}

/// Decides when a reading is due: at most every 15 minutes while the car is
/// answering, and once more when it stops.
public struct HouseChargeShare: Sendable {
    public static let interval: TimeInterval = 15 * 60
    /// A link that keeps dropping is not a string of finished drives.
    public static let endInterval: TimeInterval = 60

    private let isConfigured: Bool
    private var latest: HouseChargeReading?
    private var wasLive = false
    private var lastPostAt: Date?
    private var lastSentReadingAt: Date?

    public init(isConfigured: Bool) {
        self.isConfigured = isConfigured
    }

    /// The reading to post now, if any. Pass nil when the session has none; the
    /// last one is kept because disconnecting clears the session first.
    public mutating func update(_ reading: HouseChargeReading?, isLive: Bool, isEnabled: Bool, now: Date) -> HouseChargeReading? {
        if let reading { latest = reading }
        let ended = wasLive && !isLive
        wasLive = isLive
        guard isConfigured, isEnabled, isLive || ended, let latest else { return nil }
        if let lastSentReadingAt, latest.at <= lastSentReadingAt { return nil }
        if let lastPostAt, now.timeIntervalSince(lastPostAt) < (ended ? Self.endInterval : Self.interval) { return nil }
        lastPostAt = now
        lastSentReadingAt = latest.at
        return latest
    }

    /// The driver chose a different vehicle, so the held reading is not its.
    public mutating func forgetCar() {
        latest = nil
    }
}

public enum HouseChargeOutcome: Equatable, Sendable {
    case accepted
    /// House Explorer already has something newer. That is fine.
    case newerReadingExists
    case failed
}

public enum HouseChargeSender {
    private struct Reply: Decodable {
        let ok: Bool
        let accepted: Bool
    }

    /// Sends once, and once more only if the network failed. `isAllowed` is
    /// asked before each try, so turning the setting off stops the retry too.
    public static func send(
        _ reading: HouseChargeReading,
        key: HouseExplorerKey,
        isAllowed: @Sendable () async -> Bool,
        transport: @Sendable (URLRequest) async throws -> (Data, Int)
    ) async -> HouseChargeOutcome {
        let request = HouseChargeRequest.make(reading, key: key)
        for _ in 0..<2 {
            guard !Task.isCancelled, await isAllowed() else { return .failed }
            guard let (data, status) = try? await transport(request) else { continue }
            guard (200..<300).contains(status),
                  let reply = try? JSONDecoder().decode(Reply.self, from: data), reply.ok else { return .failed }
            return reply.accepted ? .accepted : .newerReadingExists
        }
        return .failed
    }
}
