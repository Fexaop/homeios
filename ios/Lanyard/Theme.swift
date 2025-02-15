import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    // macOS dark-mode palette
    static let lAccent = Color(hex: 0x0A84FF)
    static let lGreen = Color(hex: 0x30D158)
    static let lRed = Color(hex: 0xFF453A)
    static let lYellow = Color(hex: 0xFFD60A)
    static let lPurple = Color(hex: 0xA5A4FF)
    static let lInk = Color(hex: 0xF5F5F7)
    static let lDim = Color(hex: 0xA1A1AA)
    static let lFaint = Color(hex: 0x7C7C86)

    static let lWindow = Color(hex: 0x1C1C22)
    static let lSidebar = Color(hex: 0x16161B)
    static let lPanel = Color.white.opacity(0.055)
    static let lStroke = Color.white.opacity(0.10)
}

/// The macOS desktop behind the app window: a dark blue-violet gradient with
/// two soft colored glows.
struct DesktopBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x1A2240), Color(hex: 0x2A1E48), Color(hex: 0x111522)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color(hex: 0x0A84FF, opacity: 0.38), Color.clear],
                center: UnitPoint(x: 0.12, y: 0.08),
                startRadius: 0,
                endRadius: 360
            )
            RadialGradient(
                colors: [Color(hex: 0xBF5AF2, opacity: 0.26), Color.clear],
                center: UnitPoint(x: 0.92, y: 0.78),
                startRadius: 0,
                endRadius: 420
            )
            RadialGradient(
                colors: [Color(hex: 0x30D158, opacity: 0.10), Color.clear],
                center: UnitPoint(x: 0.5, y: 1.05),
                startRadius: 0,
                endRadius: 300
            )
        }
        .ignoresSafeArea()
    }
}

/// Small formatting helpers shared by the views.
enum Fmt {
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

    static func handshake(_ unix: Int64) -> String {
        guard unix > 0 else { return "Never connected" }
        let seconds = max(0, Int(Date().timeIntervalSince1970) - Int(unix))
        if seconds < 10 { return "Last handshake just now" }
        if seconds < 60 { return "Last handshake \(seconds)s ago" }
        if seconds < 3600 { return "Last handshake \(seconds / 60)m ago" }
        if seconds < 86400 { return "Last handshake \(seconds / 3600)h ago" }
        return "Last handshake \(seconds / 86400)d ago"
    }
}
