import BeckifyMath
import SwiftUI

extension View {
    /// Runs `start` while this screen is showing in the foreground, and `stop`
    /// when it leaves or the app goes to the background. A visited tab the user
    /// has left does not restart when they come back to the app.
    ///
    /// `.inactive` changes nothing: a call banner or Control Center covers the
    /// screen without leaving it.
    func activeWhileVisible(start: @escaping () -> Void, stop: @escaping () -> Void) -> some View {
        modifier(ActiveWhileVisible(start: start, stop: stop))
    }
}

private struct ActiveWhileVisible: ViewModifier {
    let start: () -> Void
    let stop: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var gate = ScreenActivityGate()

    func body(content: Content) -> some View {
        content
            .onAppear { run(gate.appeared()) }
            .onDisappear { run(gate.disappeared()) }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active: run(gate.becameActive())
                case .background: run(gate.enteredBackground())
                default: break
                }
            }
    }

    private func run(_ action: ScreenActivityGate.Action?) {
        switch action {
        case .start: start()
        case .stop: stop()
        case nil: break
        }
    }
}
