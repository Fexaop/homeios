import SwiftUI

/// The Devices pane: the list of allowed devices, each opening its setup card.
struct DevicesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selected: Device?

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.devices.isEmpty {
                emptyState
            } else {
                ScrollView {
                    VStack(spacing: 8) {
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
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
                }
                .scrollIndicators(.hidden)
            }
        }
        .sheet(isPresented: $model.showAdd) {
            AddDeviceView().environmentObject(model)
        }
        .sheet(item: $selected) { device in
            DeviceDetailView(device: device).environmentObject(model)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Devices")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.lInk)
                Text(summary)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.lDim)
            }
            Spacer(minLength: 4)
            Button {
                model.showAdd = true
            } label: {
                Label("Add Device", systemImage: "plus")
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var summary: String {
        let total = model.devices.count
        if total == 0 { return "No devices yet" }
        let devicesText = total == 1 ? "1 allowed device" : "\(total) allowed devices"
        return "\(devicesText) · \(model.connectedCount) connected"
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 16)
            ZStack {
                Circle()
                    .fill(Color.lAccent.opacity(0.14))
                    .frame(width: 64, height: 64)
                Image(systemName: "laptopcomputer.and.iphone")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(Color.lAccent)
            }
            Text("No devices yet")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.lInk)
            Text("Add a phone, laptop, tablet or console. Each device gets its own key and tunnel address; nothing is shared between them.")
                .font(.system(size: 12))
                .foregroundStyle(Color.lDim)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 22)
            Button {
                model.showAdd = true
            } label: {
                Label("Add Device", systemImage: "plus")
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, 2)
            Spacer(minLength: 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 14)
    }
}

/// One device in the list: name, status, tunnel address and traffic counters.
struct DeviceRow: View {
    let device: Device
    let connected: Bool
    let running: Bool
    let stats: EnginePeerStats?

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: 0x5E5CE6).opacity(0.25))
                    .frame(width: 34, height: 34)
                Image(systemName: "laptopcomputer.and.iphone")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.lPurple)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(device.name)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color.lInk)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 6, height: 6)
                    Text(statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.lDim)
                        .lineLimit(1)
                    Text("·")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.lFaint)
                    Text(device.address)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Color.lDim)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text("↓ \(Fmt.bytes(stats?.tx ?? 0))")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.lDim)
                Text("↑ \(Fmt.bytes(stats?.rx ?? 0))")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.lFaint)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.lFaint)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.lPanel))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(connected ? Color.lGreen.opacity(0.35) : Color.lStroke, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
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
