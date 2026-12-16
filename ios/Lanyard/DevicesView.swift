import SwiftUI
import UIKit

/// The Devices screen: the list of allowed devices, each opening its setup card.
struct DevicesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selected: Device?

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 14) {
                    if model.devices.isEmpty {
                        emptyState
                    } else {
                        summaryPanel
                        ForEach(model.devices) { device in
                            Button {
                                selected = device
                            } label: {
                                DeviceRow(
                                    device: device,
                                    connected: model.isConnected(device),
                                    running: model.running,
                                    stats: model.peerStats(for: device)
                                )
                            }
                            .buttonStyle(DeviceRowButtonStyle())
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
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Devices")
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
        .sheet(item: $selected) { device in
            DeviceDetailView(device: device).environmentObject(model)
        }
    }

    private var summaryPanel: some View {
        Panel {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color.lAccent.opacity(0.16))
                        .frame(width: 44, height: 44)
                    Image(systemName: "laptopcomputer.and.iphone")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.lAccent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(summary)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.lInk)
                    Text(model.running
                         ? "Devices on your Personal Hotspot connect automatically."
                         : "Start sharing from the Share tab to connect devices.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.lDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var summary: String {
        let total = model.devices.count
        if total == 0 { return "No devices yet" }
        let devicesText = total == 1 ? "1 allowed device" : "\(total) allowed devices"
        return "\(devicesText) · \(model.connectedCount) connected"
    }

    private func copyToPasteboard(_ text: String) {
        UIPasteboard.general.string = text
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private var emptyState: some View {
        Panel {
            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(Color.lAccent.opacity(0.16))
                        .frame(width: 76, height: 76)
                    Image(systemName: "laptopcomputer.and.iphone")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(Color.lAccent)
                }
                VStack(spacing: 6) {
                    Text("No Devices Yet")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.lInk)
                    Text("Add a phone, laptop, tablet, or console. Each device gets its own key and tunnel address; nothing is shared between them.")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.lDim)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button {
                    model.showAdd = true
                } label: {
                    Label("Add Device", systemImage: "plus")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .padding(.vertical, 18)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 24)
    }
}

/// One device in the list: name, status, tunnel address and traffic counters.
struct DeviceRow: View {
    let device: Device
    let connected: Bool
    let running: Bool
    let stats: EnginePeerStats?

    var body: some View {
        HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(iconTint.opacity(0.16))
                    .frame(width: 44, height: 44)
                Image(systemName: "laptopcomputer.and.iphone")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(iconTint)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(device.name)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.lInk)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 7, height: 7)
                    Text(statusText)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.lDim)
                        .lineLimit(1)
                    Text("·")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.lFaint)
                    Text(device.address)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Color.lDim)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 3) {
                Text("↓ \(Fmt.bytes(stats?.tx ?? 0))")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.lDim)
                Text("↑ \(Fmt.bytes(stats?.rx ?? 0))")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.lFaint)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.lFaint)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lanyardGlass(cornerRadius: 22, interactive: true)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var iconTint: Color {
        connected ? .lGreen : .lPurple
    }

    private var dotColor: Color {
        if connected { return .lGreen }
        if running { return (stats?.handshake ?? 0) > 0 ? .lYellow : .lFaint }
        return .lFaint
    }

    private var statusText: String {
        if connected { return "Connected" }
        if !running { return "Sharing is off" }
        if (stats?.handshake ?? 0) > 0 { return "Offline" }
        return "Waiting for device"
    }
}
