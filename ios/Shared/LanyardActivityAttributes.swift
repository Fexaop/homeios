import ActivityKit
import Foundation

/// Shared between the app and the Live Activity widget extension. The app
/// updates `ContentState` every couple of seconds while sharing so the Lock
/// Screen and Dynamic Island show live download/upload speeds.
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
