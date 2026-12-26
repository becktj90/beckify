/// Decides when a screen may hold the microphone, GPS or motion sensors.
///
/// SwiftUI keeps a visited tab alive after the user leaves it, and that hidden
/// tab still receives scene-phase changes. Starting on `.active` alone would
/// restart its sensors behind whatever screen is actually showing.
public struct ScreenActivityGate: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case start
        case stop
    }

    private var visible = false
    private var running = false

    public init() {}

    public mutating func appeared() -> Action? {
        visible = true
        return start()
    }

    public mutating func disappeared() -> Action? {
        visible = false
        return stop()
    }

    public mutating func becameActive() -> Action? {
        visible ? start() : nil
    }

    public mutating func enteredBackground() -> Action? {
        stop()
    }

    private mutating func start() -> Action? {
        guard !running else { return nil }
        running = true
        return .start
    }

    private mutating func stop() -> Action? {
        guard running else { return nil }
        running = false
        return .stop
    }
}
