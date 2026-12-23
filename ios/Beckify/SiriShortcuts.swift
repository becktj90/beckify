import AppIntents
import SwiftUI

/// Hands a Siri or Shortcuts request to the views. Nothing is filled in or
/// calculated here: a spoken job lands in search, where the existing card shows
/// every field before the user accepts it.
@MainActor
final class ShortcutRouter: ObservableObject {
    static let shared = ShortcutRouter()

    enum Request: Equatable {
        case job(String)
        case tool(ToolID)
    }

    @Published private(set) var pending: Request?
    /// Changes on every request, so the root view can switch to the Toolbox tab.
    @Published private(set) var sequence = 0

    func send(_ request: Request) {
        pending = request
        sequence += 1
    }

    func take() -> Request? {
        defer { pending = nil }
        return pending
    }
}

struct CalculateJobIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Up a Calculation"
    static var description = IntentDescription("Type or say a job, such as voltage drop 20 amps 120 volts 150 feet. Beckify shows the fields for you to check.")
    static var openAppWhenRun = true

    @Parameter(title: "Job", requestValueDialog: "What's the job?")
    var job: String

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutRouter.shared.send(.job(job))
        return .result()
    }
}

enum ShortcutTool: String, AppEnum {
    case voltageDrop, wireAmpacity, motorFLA, ohmsLaw

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Calculator"
    static var caseDisplayRepresentations: [ShortcutTool: DisplayRepresentation] = [
        .voltageDrop: "Voltage Drop",
        .wireAmpacity: "Wire Ampacity",
        .motorFLA: "Motor FLA",
        .ohmsLaw: "Ohm's Law",
    ]

    var toolID: ToolID {
        switch self {
        case .voltageDrop: return .voltageDrop
        case .wireAmpacity: return .wireAmpacity
        case .motorFLA: return .motorFLA
        case .ohmsLaw: return .ohmsLaw
        }
    }
}

struct OpenCalculatorIntent: AppIntent {
    static var title: LocalizedStringResource = "Open a Calculator"
    static var openAppWhenRun = true

    @Parameter(title: "Calculator")
    var calculator: ShortcutTool

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutRouter.shared.send(.tool(calculator.toolID))
        return .result()
    }
}

struct BeckifyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CalculateJobIntent(),
            phrases: ["Set up a calculation in \(.applicationName)", "New job in \(.applicationName)"],
            shortTitle: "Set Up a Calculation",
            systemImageName: "text.bubble"
        )
        AppShortcut(
            intent: OpenCalculatorIntent(),
            phrases: ["Open \(\.$calculator) in \(.applicationName)", "Open a calculator in \(.applicationName)"],
            shortTitle: "Open a Calculator",
            systemImageName: "function"
        )
    }
}
