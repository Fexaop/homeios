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

    // Native iOS palette that adapts to light and dark appearance.
    static let lAccent = Color(hex: 0x0A84FF)
    static let lGreen = Color(hex: 0x30D158)
    static let lRed = Color(hex: 0xFF453A)
    static let lYellow = Color(hex: 0xFFD60A)
    static let lPurple = Color(hex: 0x7D7AFF)
    static let lCyan = Color(hex: 0x64D2FF)
    static let lInk = Color.primary
    static let lDim = Color.secondary
    static let lFaint = Color.secondary.opacity(0.62)

    static let lPanel = Color.primary.opacity(0.055)
    static let lStroke = Color.primary.opacity(0.10)
}

/// The soft native background behind the glass surfaces: ambient color glows
/// over a dark (or light) gradient so the Liquid Glass materials have something
/// to refract.
struct AppBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: gradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color.lAccent.opacity(colorScheme == .dark ? 0.26 : 0.16))
                .frame(width: 360, height: 360)
                .blur(radius: 90)
                .offset(x: -140, y: -300)
            Circle()
                .fill(Color.lPurple.opacity(colorScheme == .dark ? 0.22 : 0.14))
                .frame(width: 420, height: 420)
                .blur(radius: 110)
                .offset(x: 170, y: 320)
            Circle()
                .fill(Color.lGreen.opacity(colorScheme == .dark ? 0.12 : 0.08))
                .frame(width: 280, height: 280)
                .blur(radius: 90)
                .offset(x: 40, y: 430)
        }
        .ignoresSafeArea()
    }

    private var gradientColors: [Color] {
        if colorScheme == .dark {
            return [Color(hex: 0x0A1020), Color(hex: 0x141B34), Color(hex: 0x090D18)]
        }
        return [Color(hex: 0xEAF1FF), Color(hex: 0xF3EEFF), Color(hex: 0xF6F9FF)]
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
