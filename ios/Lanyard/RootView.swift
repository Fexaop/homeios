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
}

/// The whole app: native iOS tab navigation with a navigation stack per tab.
/// On iOS 26 the system tab bar and navigation bars render as Liquid Glass.
struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var tab: Tab = .share

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                ShareView(openDevices: { tab = .devices })
            }
            .tabItem {
                Label(Tab.share.title, systemImage: Tab.share.icon)
            }
            .tag(Tab.share)

            NavigationStack {
                DevicesView()
            }
            .tabItem {
                Label(Tab.devices.title, systemImage: Tab.devices.icon)
            }
            .tag(Tab.devices)

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label(Tab.settings.title, systemImage: Tab.settings.icon)
            }
            .tag(Tab.settings)
        }
        .tint(.lAccent)
    }
}
