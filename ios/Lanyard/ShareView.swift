import SwiftUI
import UIKit

/// The home screen: paper and ink, a light status title, the floating speed card,
/// devices as plain rows, and the ink capsule to add another device.
struct ShareView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 52
    @ScaledMetric(relativeTo: .title3) private var settingsSize: CGFloat = 44

    @State private var showSettings = false
    @State private var selectedDevice: Device?

    var body: some View {
        List {
            // LANYARD and the Settings button, outside any card.
            Section {
                HStack {
                    Text("Lanyard")
                        .monoCaps()
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Lanyard")
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: settingsSize, height: settingsSize)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Settings")
                }
                statusCard
            }
            .paperRow()
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))

            if hasNotes {
                Section {
                    notes
                }
                .paperRow()
            }

            if !model.devices.isEmpty {
                Section {
                    ForEach(model.devices) { device in
                        deviceRow(device)
                    }
                } header: {
                    Text("Devices")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .textCase(nil)
                }
                .paperRow()
            }

            Section {
                VStack(spacing: 10) {
                    Button {
                        model.showAdd = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus")
                                .fontWeight(.bold)
                                .accessibilityHidden(true)
                            Text(model.devices.isEmpty ? "Add a device" : "Add another device")
                        }
                    }
                    .buttonStyle(InkCapsuleButtonStyle())
                    if model.devices.isEmpty {
                        Text("A phone, a laptop or a tablet. It takes a minute.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 20)
                    }
                }
            }
            .paperRow()
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))

            if model.running {
                Section {
                    Text("To stop, tap Stop sharing above, or turn off Personal Hotspot.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .paperRow()
            }

            Section {
                Text(footnoteText)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .paperRow()
        }
        .listStyle(.grouped)
        .listSectionSpacing(.compact)
        .paperList()
        .tint(Theme.ink)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: model.running)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: model.errorMessage)
        .navigationTitle("Lanyard")
        .toolbar(.hidden, for: .navigationBar)
        // Paper over the status bar, so nothing shows behind the clock.
        .overlay(alignment: .top) {
            GeometryReader { geometry in
                Theme.paper
                    .frame(height: geometry.safeAreaInsets.top)
                    .ignoresSafeArea(edges: .top)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(model)
        }
        .sheet(isPresented: $model.showAdd) {
            AddDeviceView().environmentObject(model)
        }
        .navigationDestination(item: $selectedDevice) { device in
            DeviceDetailView(device: device).environmentObject(model)
        }
    }

    // MARK: Status card

    private var statusTitle: String {
        model.running ? "Sharing" : "Not sharing"
    }

    private var statusHeadline: String {
        if model.running {
            let host = model.activeHost ?? model.endpointHost
            let total = model.devices.count
            let connected = model.connectedCount
            if connected == 1 && total <= 1 { return "1 device connected" }
            if total == 0 { return "Hotspot \(host), no devices yet" }
            if connected == 0 { return "Hotspot \(host), no devices connected" }
            return "\(connected) of \(total) devices connected"
        }
        if let host = model.hotspot {
            return "Hotspot on at \(host). Start sharing when you're ready."
        }
        return "Turn on Personal Hotspot, then start sharing."
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(statusTitle)
                    .font(.system(size: min(titleSize, 80), weight: .light))
                    .tracking(-1)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                    .accessibilityAddTraits(.isHeader)
                if model.running {
                    Circle()
                        .fill(Theme.live)
                        .frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                }
            }
            Text(statusHeadline)
                .font(.callout)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            statusBody
                .padding(.top, 28)
        }
        .padding(.top, 36)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var statusBody: some View {
        if model.running {
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: 14) {
                    SpeedRow(down: model.downSpeed, up: model.upSpeed)
                    SpeedHistoryGraph(down: model.downHistory, up: model.upHistory)
                }
                .liveCard()

                Button(action: toggleSharing) {
                    HStack(spacing: 8) {
                        Image(systemName: "stop.fill")
                            .font(.footnote)
                            .accessibilityHidden(true)
                        Text("Stop sharing")
                    }
                }
                .buttonStyle(InkOutlineButtonStyle())
                .disabled(model.busy)
                .opacity(model.busy ? 0.55 : 1)
            }
        } else {
            Button(action: toggleSharing) {
                HStack(spacing: 8) {
                    Image(systemName: "power")
                        .accessibilityHidden(true)
                    Text("Start sharing")
                }
            }
            .buttonStyle(InkCapsuleButtonStyle())
            .disabled(model.busy)
            .opacity(model.busy ? 0.55 : 1)
        }
    }

    // MARK: Notices

    private var hasNotes: Bool {
        model.errorMessage != nil || model.localNetworkDenied || (model.running && !model.liveActivitiesEnabled)
    }

    @ViewBuilder private var notes: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let message = model.errorMessage {
                WarningBox(message)
            }
            if model.localNetworkDenied {
                WarningBox(
                    "Allow Local Network access in Settings › Lanyard › Local Network. Without it, devices can reach Lanyard but its replies are blocked.",
                    title: "Local Network is off for Lanyard",
                    actionTitle: "Open Settings",
                    action: openSystemSettings
                )
            }
            if model.running && !model.liveActivitiesEnabled {
                WarningBox(
                    "Live Activities are off for Lanyard, so the on/off indicator won't appear on the Lock Screen or in the Dynamic Island.",
                    title: "Live Activities are off",
                    actionTitle: "Open Settings",
                    action: openSystemSettings
                )
            }
        }
    }

    // MARK: Devices

    private func deviceRow(_ device: Device) -> some View {
        let stats = model.peerStats(for: device)
        let connected = model.isConnected(device)
        let state: String
        if connected {
            state = "Connected"
        } else if !model.running {
            state = "Not connected"
        } else if (stats?.handshake ?? 0) > 0 {
            state = "Offline"
        } else {
            state = "Waiting for device"
        }
        let total = (stats?.tx ?? 0) + (stats?.rx ?? 0)
        let used = total > 0 ? "\(Fmt.bytes(total)) this session" : "Not used this session"
        return Button {
            selectedDevice = device
        } label: {
            HomeDeviceRow(name: device.name, connected: connected, state: state, used: used)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                copyToPasteboard(model.wireGuardConfig(for: device))
            } label: {
                Label("Copy WireGuard Config", systemImage: "doc.on.doc")
            }
            Button {
                copyToPasteboard(model.proxyEndpoint)
            } label: {
                Label("Copy Proxy Address", systemImage: "network")
            }
        }
    }

    private var footnoteText: String {
        if model.running {
            return "Traffic leaves from this iPhone as its own connections. Live speeds are on this screen; the Lock Screen only shows that Lanyard is on."
        }
        return "Share the iPhone's own connection as its own traffic — no VPN profile, no account, no cloud."
    }

    private func copyToPasteboard(_ text: String) {
        UIPasteboard.general.string = text
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private func toggleSharing() {
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.prepare()
        model.toggle()
        if model.errorMessage == nil {
            impact.impactOccurred()
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

/// A device row on the home screen: a dash and the name, what it used on the right,
/// and its state in words under it, after the live dot when it's connected.
struct HomeDeviceRow: View {
    let name: String
    let connected: Bool
    let state: String
    let used: String

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        nameText.lineLimit(1)
                        Spacer(minLength: 8)
                        usedText.lineLimit(1)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        nameText
                        usedText
                    }
                }
                HStack(spacing: 6) {
                    if connected {
                        Circle()
                            .fill(Theme.live)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                    }
                    Text(state).fixedSize(horizontal: false, vertical: true)
                }
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            RowMarkView(mark: .page)
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
    }

    private var nameText: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            DashMark(space: true)
            Text(name)
                .foregroundStyle(connected ? Theme.ink : Theme.secondary)
        }
    }

    private var usedText: some View {
        Text(used)
            .font(.subheadline)
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
