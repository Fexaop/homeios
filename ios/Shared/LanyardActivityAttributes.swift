import ActivityKit
import Foundation

/// Shared between the app and the Live Activity widget extension. The widget
/// only shows whether Lanyard is on; the extra counters stay in the state so
/// the app and widget can share one payload across versions.
struct LanyardActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var downSpeed: Double
        var upSpeed: Double
        var downTotal: UInt64
        var upTotal: UInt64
        var connectedDevices: Int
        var totalDevices: Int
        var isRunning: Bool
        var updatedAt: Date
    }

    var startedAt: Date
    var hotspot: String
    var wgEndpoint: String
    var proxyEndpoint: String
}
