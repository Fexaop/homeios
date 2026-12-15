import ActivityKit
import Foundation
import SwiftUI
import WidgetKit

@main
struct LanyardWidgetsBundle: WidgetBundle {
    var body: some Widget {
        LanyardLiveActivity()
    }
}

/// The live dot colour from the app's paper and ink look.
private enum ActivityTint {
    static let live = Color(red: 0.898, green: 0.263, blue: 0.184)
}

/// A very small Live Activity: just whether Lanyard is on.
struct LanyardLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LanyardActivityAttributes.self) { context in
            LockScreenLiveActivityView(isRunning: context.state.isRunning)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(context.state.isRunning ? ActivityTint.live : Color.secondary.opacity(0.45))
                            .frame(width: 8, height: 8)
                        Text("Lanyard")
                            .font(.system(size: 14, weight: .semibold))
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.isRunning ? "On" : "Off")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Lanyard")
                        .accessibilityValue(context.state.isRunning ? "On" : "Off")
                }
            } compactLeading: {
                Circle()
                    .fill(context.state.isRunning ? ActivityTint.live : Color.secondary.opacity(0.45))
                    .frame(width: 8, height: 8)
                    .accessibilityLabel("Lanyard")
                    .accessibilityValue(context.state.isRunning ? "On" : "Off")
            } compactTrailing: {
                Text(context.state.isRunning ? "On" : "Off")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityLabel("Lanyard")
                    .accessibilityValue(context.state.isRunning ? "On" : "Off")
            } minimal: {
                Circle()
                    .fill(context.state.isRunning ? ActivityTint.live : Color.secondary.opacity(0.45))
                    .frame(width: 9, height: 9)
                    .accessibilityLabel("Lanyard")
                    .accessibilityValue(context.state.isRunning ? "On" : "Off")
            }
            .keylineTint(ActivityTint.live)
        }
    }
}

/// Lock Screen presentation: one short line, a dot and whether Lanyard is on.
private struct LockScreenLiveActivityView: View {
    let isRunning: Bool

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(isRunning ? ActivityTint.live : Color.secondary.opacity(0.45))
                .frame(width: 7, height: 7)
            Text("Lanyard")
                .font(.system(size: 13, weight: .semibold))
            Text(isRunning ? "On" : "Off")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lanyard")
        .accessibilityValue(isRunning ? "On" : "Off")
    }
}
