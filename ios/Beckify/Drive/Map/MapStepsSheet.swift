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
        let symbol: String
    }

    private var rows: [Row] {
        if let engine = model.engine {
            var result: [Row] = []
            if let current = engine.currentStep {
                result.append(Row(id: engine.currentStepIndex, instructions: current.instructions,
                                  distanceMeters: 0, isCurrent: true, symbol: "location.north.line.fill"))
            }
            for (offset, item) in engine.upcomingSteps.enumerated() {
                let index = engine.currentStepIndex + 1 + offset
                result.append(Row(id: index, instructions: item.step.instructions,
                                  distanceMeters: item.distanceMeters, isCurrent: false,
                                  symbol: (engine.maneuver(at: index) ?? .straight).symbolName))
            }
            return result
        }
        guard let plan = model.selectedRoute?.plan else { return [] }
        var at = 0.0
        return zip(plan.steps, plan.maneuvers).enumerated().compactMap { index, item in
            defer { at += item.0.distanceMeters }
            // The drive to the first turn has no instruction of its own.
            guard !item.0.instructions.isEmpty else { return nil }
            return Row(id: index, instructions: item.0.instructions, distanceMeters: at,
                       isCurrent: false, symbol: item.1.symbolName)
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
                            Image(systemName: row.symbol)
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
