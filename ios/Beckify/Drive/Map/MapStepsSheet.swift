import BeckifyMath
import SwiftUI

/// The maneuver list: during guidance it shows the current step and
/// everything still ahead (from the engine); while planning it shows the
/// selected route's full step list. Distances are the distance at which
/// each maneuver happens, in the driver's units.
struct MapStepsSheet: View {
    @ObservedObject var model: DriveMapModel
    let units: DriveUnitPreference
    @Environment(\.dismiss) private var dismiss

    private struct Row: Identifiable {
        let id: Int
        let instructions: String
        let distanceMeters: Double
        let isCurrent: Bool
    }

    private var rows: [Row] {
        if let engine = model.engine {
            var result: [Row] = []
            if let current = engine.currentStep {
                result.append(Row(id: engine.currentStepIndex, instructions: current.instructions,
                                  distanceMeters: 0, isCurrent: true))
            }
            for (offset, item) in engine.upcomingSteps.enumerated() {
                result.append(Row(id: engine.currentStepIndex + 1 + offset, instructions: item.step.instructions,
                                  distanceMeters: item.distanceMeters, isCurrent: false))
            }
            return result
        }
        guard let plan = model.selectedRoute?.plan else { return [] }
        var at = 0.0
        return plan.steps.enumerated().map { index, step in
            defer { at += step.distanceMeters }
            return Row(id: index, instructions: step.instructions, distanceMeters: at, isCurrent: false)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if rows.isEmpty {
                    ContentUnavailableView(
                        "No steps yet",
                        systemImage: "list.bullet",
                        description: Text("Steps appear once a route is calculated.")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(rows) { row in
                        HStack(spacing: 12) {
                            Image(systemName: row.isCurrent ? "location.north.line.fill" : "arrow.turn.up.right")
                                .foregroundStyle(row.isCurrent ? DriveTheme.accent : DriveTheme.muted)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.instructions.isEmpty ? "Continue" : row.instructions)
                                    .font(row.isCurrent ? .body.weight(.semibold) : .body)
                                    .foregroundStyle(DriveTheme.text)
                                Text(row.isCurrent ? "now" : distanceText(row.distanceMeters))
                                    .font(.caption)
                                    .foregroundStyle(DriveTheme.muted)
                            }
                        }
                        .listRowBackground(row.isCurrent ? DriveTheme.elevated : DriveTheme.surface)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(DriveTheme.background)
            .navigationTitle(model.destinationName ?? "Steps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark) // Part of the always-dark map surface.
    }

    private func distanceText(_ meters: Double) -> String {
        switch units.speed {
        case .mph:
            let miles = meters / 1_609.344
            if miles >= 0.1 {
                return String(format: "in %.1f mi", miles)
            }
            return "in \(Int((meters / 0.3048 / 10).rounded()) * 10) ft"
        case .kmh:
            if meters >= 1_000 {
                return String(format: "in %.1f km", meters / 1_000)
            }
            return "in \(Int(meters)) m"
        }
    }
}
