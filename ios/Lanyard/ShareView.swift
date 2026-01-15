import SwiftUI
import UIKit

/// The main pane: a power orb, status, errors, and while sharing, a traffic
/// graph plus the WireGuard and proxy endpoints.
struct ShareView: View {
    @EnvironmentObject private var model: AppModel
    let openDevices: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                if let message = model.errorMessage {
                    Banner(text: message)
                }
                if model.localNetworkDenied {
                    localNetworkBanner
                }
                if model.running {
                    runningContent
                } else {
                    idleContent
                }
            }
            .padding(14)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $model.showAdd) {
            AddDeviceView().environmentObject(model)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 8) {
            Button(action: model.toggle) {
                ZStack {
                    Circle()
                        .fill(orbFill)
                        .frame(width: 112, height: 112)
                    Circle()
                        .strokeBorder(orbStroke, lineWidth: 1.5)
                        .frame(width: 112, height: 112)
                    Image(systemName: "power")
                        .font(.system(size: 42, weight: .medium))
                        .foregroundStyle(model.running ? Color.white : Color.lDim)
                }
                .shadow(
                    color: model.running ? Color.lGreen.opacity(0.45) : Color.black.opacity(0.35),
                    radius: 18,
                    x: 0,
                    y: 6
                )
            }
            .buttonStyle(.plain)
            .disabled(model.busy)
            .accessibilityLabel(model.running ? "Stop sharing" : "Start sharing")

            Text(model.running ? "Sharing is on" : "Sharing is off")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(Color.lInk)
            Text(statusLine)
                .font(.system(size: 12))
                .foregroundStyle(Color.lDim)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 2)
    }

    private var orbFill: LinearGradient {
        LinearGradient(
            colors: model.running
                ? [Color(hex: 0x34C759), Color(hex: 0x0A84FF)]
                : [Color.white.opacity(0.12), Color.white.opacity(0.04)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var orbStroke: Color {
        model.running ? Color.white.opacity(0.35) : Color.white.opacity(0.14)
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

    private var localNetworkBanner: some View {
        Banner(
            text: "Local Network access is off. iOS won't let Lanyard answer devices on your hotspot until you allow it in Settings › Lanyard › Local Network.",
            color: .lYellow,
            icon: "exclamationmark.triangle.fill",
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
        VStack(spacing: 12) {
            Panel("How it works") {
                VStack(alignment: .leading, spacing: 10) {
                    StepRow(number: "1", text: "Turn on Personal Hotspot and have the device join your iPhone's Wi-Fi.")
                    StepRow(number: "2", text: "Tap the power button above. Lanyard starts listening on the hotspot only.")
                    StepRow(number: "3", text: "Add the device and scan its QR code with WireGuard — or point it at Lanyard's proxy.")
                }
            }
            if let host = model.hotspot {
                Panel("Endpoints") {
                    VStack(spacing: 6) {
                        CopyRow(icon: "lock.shield", title: "WireGuard", value: "\(host):\(model.settings.wgPort)")
                        CopyRow(icon: "network", title: "HTTP / SOCKS5 proxy", value: "\(host):\(model.settings.proxyPort)")
                    }
                }
            }
            Text("Share the iPhone's own connection as its own traffic — no VPN profile, no account, no cloud.")
                .font(.system(size: 11))
                .foregroundStyle(Color.lFaint)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
        }
    }

    // MARK: Running

    private var runningContent: some View {
        VStack(spacing: 12) {
            trafficPanel
            endpointsPanel
            if model.devices.isEmpty {
                noDevicesPanel
            } else {
                devicesSummaryPanel
            }
            Text("Traffic leaves from this iPhone as its own connections — no VPN profile, no account, no cloud.")
                .font(.system(size: 11))
                .foregroundStyle(Color.lFaint)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
        }
    }

    private var trafficPanel: some View {
        let peak = max((model.downHistory + model.upHistory).max() ?? 0, 1)
        return Panel("Traffic") {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    SparklineFill(values: model.downHistory, peak: peak)
                        .fill(
                            LinearGradient(
                                colors: [Color.lAccent.opacity(0.35), Color.lAccent.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    Sparkline(values: model.upHistory, peak: peak)
                        .stroke(Color.lGreen, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    Sparkline(values: model.downHistory, peak: peak)
                        .stroke(Color.lAccent, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                }
                .frame(height: 62)
                .padding(.horizontal, 4)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.18)))
                HStack(alignment: .top, spacing: 8) {
                    SpeedStat(
                        title: "Download",
                        value: Fmt.speed(model.downSpeed),
                        total: Fmt.bytes(model.stats?.down ?? 0),
                        color: .lAccent
                    )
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
        Panel("Endpoints") {
            VStack(spacing: 6) {
                CopyRow(icon: "lock.shield", title: "WireGuard", value: model.wireGuardEndpoint)
                CopyRow(icon: "network", title: "HTTP / SOCKS5 proxy", value: model.proxyEndpoint)
            }
        }
    }

    private var noDevicesPanel: some View {
        Panel("Devices") {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("No devices yet")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.lInk)
                    Text("Add a device to get a WireGuard QR code or the proxy address.")
                        .font(.system(size: 11))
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
        Panel("Devices") {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(model.connectedCount) of \(model.devices.count) connected")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.lInk)
                    Text(model.connectedCount == 0
                         ? "Open WireGuard on a device (or set its proxy) to connect it."
                         : "Connected devices' traffic is re-opened by this iPhone.")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.lDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button("Manage", action: openDevices)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }
}
