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

/// Lock Screen Live Activity and Dynamic Island presentation for Lanyard.
/// Shows live download/upload speeds, session totals and connected devices.
struct LanyardLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LanyardActivityAttributes.self) { context in
            LockScreenLiveActivityView(context: context)
                .activityBackgroundTint(Color(red: 0.04, green: 0.07, blue: 0.13).opacity(0.92))
                .activitySystemActionForegroundColor(Color.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 9) {
                        ZStack {
                            Circle()
                                .fill(Color.green.opacity(0.22))
                                .frame(width: 36, height: 36)
                            Image(systemName: "antenna.radiowaves.left.and.right")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color.green)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Lanyard")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color.white)
                            HStack(spacing: 5) {
                                Text(context.state.isRunning ? "Sharing" : "Stopped")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.white.opacity(0.65))
                                if context.state.isRunning {
                                    Text(context.attributes.startedAt, style: .timer)
                                        .font(.system(size: 11, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(Color.white.opacity(0.65))
                                }
                            }
                        }
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Label("\(context.state.connectedDevices)/\(context.state.totalDevices)", systemImage: "laptopcomputer.and.iphone")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white)
                        Text(context.attributes.hotspot)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.65))
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 10) {
                        DynamicSpeedPill(
                            icon: "arrow.down",
                            title: "Download",
                            value: ActivityFormat.speed(context.state.downSpeed),
                            tint: .cyan
                        )
                        DynamicSpeedPill(
                            icon: "arrow.up",
                            title: "Upload",
                            value: ActivityFormat.speed(context.state.upSpeed),
                            tint: .green
                        )
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.cyan)
                    Text(ActivityFormat.compactSpeed(context.state.downSpeed))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: 60)
            } compactTrailing: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.green)
                    Text(ActivityFormat.compactSpeed(context.state.upSpeed))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: 60)
            } minimal: {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.green)
            }
            .keylineTint(Color.green)
        }
    }
}

private struct DynamicSpeedPill: View {
    let icon: String
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .background(Circle().fill(tint.opacity(0.18)))
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.6))
                Text(value)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.10))
        )
    }
}

private struct LockScreenLiveActivityView: View {
    let context: ActivityViewContext<LanyardActivityAttributes>

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.green.opacity(0.22))
                        .frame(width: 38, height: 38)
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.green)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lanyard")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.white)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(context.state.isRunning ? Color.green : Color.white.opacity(0.4))
                            .frame(width: 6, height: 6)
                        Text(context.state.isRunning ? "Sharing" : "Stopped")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.72))
                        if context.state.isRunning {
                            Text(context.attributes.startedAt, style: .timer)
                                .font(.system(size: 12, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Color.white.opacity(0.72))
                        }
                    }
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(context.state.connectedDevices)/\(context.state.totalDevices) connected")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.85))
                    Text(context.attributes.hotspot)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
            }
            HStack(spacing: 10) {
                LockScreenSpeedCard(
                    icon: "arrow.down",
                    title: "Download",
                    speed: ActivityFormat.speed(context.state.downSpeed),
                    total: ActivityFormat.bytes(context.state.downTotal),
                    tint: .cyan
                )
                LockScreenSpeedCard(
                    icon: "arrow.up",
                    title: "Upload",
                    speed: ActivityFormat.speed(context.state.upSpeed),
                    total: ActivityFormat.bytes(context.state.upTotal),
                    tint: .green
                )
            }
            HStack {
                Text(context.attributes.wgEndpoint)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.48))
                Spacer(minLength: 4)
                Text("Updated \(context.state.updatedAt.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.48))
            }
        }
        .padding(16)
    }
}

private struct LockScreenSpeedCard: View {
    let icon: String
    let title: String
    let speed: String
    let total: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(tint)
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(Color.white.opacity(0.6))
            }
            Text(speed)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .contentTransition(.numericText())
            Text("\(total) total")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.5))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

private enum ActivityFormat {
    static func bytes(_ count: UInt64) -> String {
        let value = Double(count)
        if value < 1024 { return "\(Int(value)) B" }
        let kb = value / 1024
        if kb < 1024 { return String(format: "%.1f KB", kb) }
        let mb = kb / 1024
        if mb < 1024 { return String(format: "%.1f MB", mb) }
        return String(format: "%.2f GB", mb / 1024)
    }

    static func speed(_ bytesPerSecond: Double) -> String {
        let value = max(0, bytesPerSecond)
        if value < 1 { return "0 KB/s" }
        let kb = value / 1024
        if kb < 1024 { return String(format: "%.0f KB/s", kb) }
        let mb = kb / 1024
        if mb < 10 { return String(format: "%.2f MB/s", mb) }
        return String(format: "%.1f MB/s", mb)
    }

    /// Short speed label for the compact Dynamic Island, e.g. "1.2M".
    static func compactSpeed(_ bytesPerSecond: Double) -> String {
        let value = max(0, bytesPerSecond)
        let kb = value / 1024
        if kb < 1 { return "0K" }
        if kb < 1000 { return String(format: "%.0fK", kb) }
        let mb = kb / 1024
        if mb < 10 { return String(format: "%.1fM", mb) }
        if mb < 1000 { return String(format: "%.0fM", mb) }
        return String(format: "%.1fG", mb / 1024)
    }
}
