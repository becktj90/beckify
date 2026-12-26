import Foundation

/// When to reopen the adapter link after it drops.
///
/// Only the driver's own disconnect ends the session. A drop, however many in
/// a row, is retried with a growing pause so a parked car is not hammered.
public struct OBDReconnectPolicy: Equatable, Sendable {
    public static let maximumDelay: TimeInterval = 30

    private var drops = 0
    /// False after the driver disconnects, until they connect again.
    public private(set) var allowsRestore = true

    public init() {}

    /// Seconds to wait before reconnecting, or nil when the driver ended the session.
    public mutating func delayAfterDrop() -> TimeInterval? {
        guard allowsRestore else { return nil }
        defer { drops += 1 }
        guard drops > 0 else { return 0 }
        return min(pow(2, Double(min(drops, 10) - 1)), Self.maximumDelay)
    }

    public mutating func wentLive() {
        drops = 0
    }

    public mutating func driverConnected() {
        drops = 0
        allowsRestore = true
    }

    public mutating func driverDisconnected() {
        allowsRestore = false
    }
}

public enum OBDLinkHealth {
    /// True once every reading on screen has expired. An adapter on a powered
    /// port keeps answering NO DATA with the ignition off, so timeouts alone
    /// do not show that the car went quiet.
    public static func isQuiet(lastReadingAt: Date?, now: Date) -> Bool {
        guard let lastReadingAt else { return false }
        return now.timeIntervalSince(lastReadingAt) > OBDReadingBook.staleAfter
    }
}
