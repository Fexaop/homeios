import SwiftUI
import UIKit

/// The main screen: a Liquid Glass power orb, live traffic and endpoints.
struct ShareView: View {
    @EnvironmentObject private var model: AppModel
    let openDevices: () -> Void

    @State private var orbPulse = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) {
                    if let message = model.errorMessage {
                        Banner(text: message)
                    }
                    if model.localNetworkDenied {
                        localNetworkBanner
                    }
                    if model.running && !model.liveActivitiesEnabled {
                        liveActivityBanner
                    }
                    heroCard
                    if model.running {
                        runningContent
                    } else {
                        idleContent
                    }
                    footnote
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Share")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    model.showAdd = true
                } label: {
                    Label("Add Device", systemImage: "plus")
                }
                .accessibilityLabel("Add Device")
            }
        }
        .sheet(isPresented: $model.showAdd) {
            AddDeviceView().environmentObject(model)
        }
        .onAppear {
            refreshPulse()
        }
        .onChange(of: model.running) { _, _ in
            refreshPulse()
        }
    }

    // MARK: Hero

    private var heroCard: some View {
        VStack(spacing: 18) {
            Button(action: toggleSharing) {
                ZStack {
                    if model.running {
                        Circle()
                            .fill(Color.lGreen.opacity(0.30))
                            .frame(width: 154, height: 154)
                            .blur(radius: 16)
                            .scaleEffect(orbPulse ? 1.07 : 0.93)
                    }
                    Circle()
                        .fill(orbFill)
                        .frame(width: 132, height: 132)
                    Circle()
                        .strokeBorder(orbStroke, lineWidth: 1.5)
                        .frame(width: 132, height: 132)
                    Image(systemName: "power")
                        .font(.system(size: 48, weight: .semibold))
                        .foregroundStyle(model.running ? Color.white : Color.lDim)
                }
                .frame(width: 158, height: 158)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(model.busy)
            .accessibilityLabel(model.running ? "Stop sharing" : "Start sharing")
            .overlay {
                if model.busy {
                    ProgressView()
                        .tint(.white)
                }
            }

            VStack(spacing: 6) {
                Text(model.running ? "Sharing is On" : "Sharing is Off")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.lInk)
                Text(statusLine)
                    .font(.system(size: 14))
                    .foregroundStyle(Color.lDim)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if model.running {
                GlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        statusChip(icon: "wifi", text: model.activeHost ?? model.endpointHost)
                        statusChip(icon: "laptopcomputer.and.iphone", text: "\(model.connectedCount)/\(model.devices.count) connected")
                    }
                }
            }
        }
        .padding(.vertical, 22)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        .lanyardGlass(cornerRadius: 32)
    }

    private func refreshPulse() {
        if model.running {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                orbPulse = true
            }
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                orbPulse = false
            }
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

    private var orbFill: LinearGradient {
        LinearGradient(
            colors: model.running
                ? [Color(hex: 0x34C759), Color(hex: 0x0A84FF)]
                : [Color.primary.opacity(0.15), Color.primary.opacity(0.05)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var orbStroke: Color {
        model.running ? Color.white.opacity(0.35) : Color.primary.opacity(0.14)
    }

    private var statusLine: String {
        if model.running {
            let host = model.activeHost ?? model.endpointHost
            let total = model.devices.count
            let connected = model.connectedCount
            let devicesText = total == 1 ? "1 device" : "\(total) devices"
            return "Hotspot \(host) · \(devicesText), \(connected) connected"
        }
        if let host = model.hotspot {
            return "Personal Hotspot is on at \(host). Tap to start sharing."
        }
        return "Turn on Personal Hotspot, then tap to start."
    }

    private func statusChip(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(Color.lDim)
            .lineLimit(1)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.primary.opacity(0.07)))
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private var localNetworkBanner: some View {
        Banner(
            text: "Local Network access is off. iOS won't let Lanyard answer devices on your hotspot until you allow it in Settings › Lanyard › Local Network.",
            color: .lYellow,
            icon: "exclamationmark.triangle.fill",
            actionTitle: "Open Settings",
            action: openSystemSettings
        )
    }

    private var liveActivityBanner: some View {
        Banner(
            text: "Live Activities are off for Lanyard, so live speeds won't appear on the Lock Screen or in the Dynamic Island. You can turn them on in Settings › Lanyard › Live Activities.",
            color: .lYellow,
            icon: "bell.slash.fill",
            actionTitle: "Open Settings",
            action: openSystemSettings
        )
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: Idle

    private var idleContent: some View {
        VStack(spacing: 16) {
            Panel("How It Works", systemImage: "sparkles") {
                VStack(alignment: .leading, spacing: 12) {
                    StepRow(number: "1", text: "Turn on Personal Hotspot and have the device join your iPhone's Wi-Fi.")
                    StepRow(number: "2", text: "Tap the power button above. Lanyard starts listening on the hotspot only.")
                    StepRow(number: "3", text: "Add the device and scan its QR code with WireGuard — or point it at Lanyard's proxy.")
                }
            }
            if let host = model.hotspot {
                Panel("Endpoints", systemImage: "point.3.connected.trianglepath.dotted") {
                    VStack(spacing: 10) {
                        CopyRow(icon: "lock.shield", title: "WireGuard", value: "\(host):\(model.settings.wgPort)")
                        Divider().opacity(0.5)
                        CopyRow(icon: "network", title: "HTTP / SOCKS5 Proxy", value: "\(host):\(model.settings.proxyPort)")
                    }
                }
            }
        }
    }

    // MARK: Running

    private var runningContent: some View {
        VStack(spacing: 16) {
            trafficPanel
            endpointsPanel
            if model.devices.isEmpty {
                noDevicesPanel
            } else {
                devicesSummaryPanel
            }
        }
    }

    private var trafficPanel: some View {
        let peak = max((model.downHistory + model.upHistory).max() ?? 0, 1)
        return Panel("Live Traffic", systemImage: "waveform.path.ecg") {
            VStack(alignment: .leading, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                    SparklineFill(values: model.downHistory, peak: peak)
                        .fill(
                            LinearGradient(
                                colors: [Color.lAccent.opacity(0.38), Color.lAccent.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    Sparkline(values: model.upHistory, peak: peak)
                        .stroke(Color.lGreen, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    Sparkline(values: model.downHistory, peak: peak)
                        .stroke(Color.lAccent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                .frame(height: 112)
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
                HStack(alignment: .top, spacing: 16) {
                    SpeedStat(
                        title: "Download",
                        value: Fmt.speed(model.downSpeed),
                        total: Fmt.bytes(model.stats?.down ?? 0),
                        color: .lAccent
                    )
                    Divider().frame(height: 48)
                    SpeedStat(
                        title: "Upload",
                        value: Fmt.speed(model.upSpeed),
                        total: Fmt.bytes(model.stats?.up ?? 0),
                        color: .lGreen
                    )
                }
            }
        }
    }

    private var endpointsPanel: some View {
        Panel("Endpoints", systemImage: "point.3.connected.trianglepath.dotted") {
            VStack(spacing: 10) {
                CopyRow(icon: "lock.shield", title: "WireGuard", value: model.wireGuardEndpoint)
                Divider().opacity(0.5)
                CopyRow(icon: "network", title: "HTTP / SOCKS5 Proxy", value: model.proxyEndpoint)
            }
        }
    }

    private var noDevicesPanel: some View {
        Panel("Devices", systemImage: "laptopcomputer.and.iphone") {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("No Devices Yet")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.lInk)
                    Text("Add a device to get a WireGuard QR code or the proxy address.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.lDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button {
                    model.showAdd = true
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private var devicesSummaryPanel: some View {
        Panel("Devices", systemImage: "laptopcomputer.and.iphone") {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(model.connectedCount) of \(model.devices.count) connected")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.lInk)
                    Text(model.connectedCount == 0
                         ? "Open WireGuard on a device (or set its proxy) to connect it."
                         : "Connected devices' traffic is re-opened by this iPhone.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.lDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button("Manage", action: openDevices)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private var footnote: some View {
        Text(model.running
             ? "Traffic leaves from this iPhone as its own connections. Live speeds appear on the Lock Screen and in the Dynamic Island."
             : "Share the iPhone's own connection as its own traffic — no VPN profile, no account, no cloud.")
            .font(.system(size: 12))
            .foregroundStyle(Color.lFaint)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
    }
}
