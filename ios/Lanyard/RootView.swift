import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case share, devices, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .share: return "Share"
        case .devices: return "Devices"
        case .settings: return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .share: return "antenna.radiowaves.left.and.right"
        case .devices: return "laptopcomputer.and.iphone"
        case .settings: return "gearshape"
        }
    }

    var windowTitle: String {
        switch self {
        case .share: return "Lanyard — Share"
        case .devices: return "Lanyard — Devices"
        case .settings: return "Lanyard — Settings"
        }
    }

    var tint: [Color] {
        switch self {
        case .share: return [Color(hex: 0x32D74B), Color(hex: 0x0A84FF)]
        case .devices: return [Color(hex: 0x5E5CE6), Color(hex: 0xBF5AF2)]
        case .settings: return [Color(hex: 0x8E8E93), Color(hex: 0x48484A)]
        }
    }
}

/// The whole app: desktop background, menu bar, one macOS-style window and a
/// small dock. The window holds the title bar, sidebar and the selected pane.
struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var tab: Tab = .share

    var body: some View {
        ZStack {
            DesktopBackground()
            VStack(spacing: 0) {
                MenuBar()
                    .frame(height: 26)
                    .padding(.horizontal, 16)
                window
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
                Dock(tab: $tab)
                    .padding(.bottom, 6)
            }
        }
        .background(Color.black)
    }

    private var window: some View {
        VStack(spacing: 0) {
            TitleBar(title: tab.windowTitle)
            Rectangle()
                .fill(Color.lStroke)
                .frame(height: 1)
            HStack(spacing: 0) {
                Sidebar(tab: $tab, running: model.running)
                Rectangle()
                    .fill(Color.lStroke)
                    .frame(width: 1)
                pane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: 560, maxHeight: .infinity)
        .background(Color.lWindow)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.55), radius: 26, x: 0, y: 16)
    }

    @ViewBuilder private var pane: some View {
        switch tab {
        case .share:
            ShareView(openDevices: { tab = .devices })
        case .devices:
            DevicesView()
        case .settings:
            SettingsView()
        }
    }
}
