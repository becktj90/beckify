import ActivityKit
import SwiftUI
import WidgetKit

@main
struct BeckifyWidgets: WidgetBundle {
    var body: some Widget { DriveLiveActivityWidget() }
}

struct DriveLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DriveActivityAttributes.self) { context in
            HStack {
                Label("Drive", systemImage: "car.fill").font(.headline)
                Spacer()
                VStack(alignment: .trailing) {
                    elapsed(context).font(.title2.monospacedDigit())
                    Text(context.isStale ? "\(context.state.distance) · paused" : context.state.distance)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Label("Drive", systemImage: "car.fill") }
                DynamicIslandExpandedRegion(.trailing) { elapsed(context).monospacedDigit() }
                DynamicIslandExpandedRegion(.bottom) { Text(context.state.distance).font(.title3) }
            } compactLeading: {
                Image(systemName: "car.fill")
            } compactTrailing: {
                Text(context.state.distance).monospacedDigit()
            } minimal: {
                Image(systemName: "car.fill")
            }
        }
    }

    private func elapsed(_ context: ActivityViewContext<DriveActivityAttributes>) -> some View {
        Text(timerInterval: context.attributes.startedAt...context.attributes.startedAt.addingTimeInterval(8 * 3600), countsDown: false)
            .multilineTextAlignment(.trailing)
    }
}
