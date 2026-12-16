import SwiftUI
import UIKit

/// One device's screen, pushed from the home screen.
/// Paper and ink: its name big on top, its connection, its setup QR and config, the proxy,
/// and rename and remove at the bottom.
struct DeviceDetailView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var device: Device
    @State private var renameText = ""
    @State private var showingRename = false
    @State private var confirmRemove = false
    @State private var copied = false
    @State private var copyReset: Task<Void, Never>?

    init(device: Device) {
        _device = State(initialValue: device)
    }

    private var connected: Bool { model.isConnected(device) }
    private var peer: EnginePeerStats? { model.peerStats(for: device) }
    private var config: String { model.wireGuardConfig(for: device) }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    BigTitle(device.name, live: connected)
                    Text(statusTitle)
                        .font(.body)
                        .tracking(0.4)
                        .foregroundStyle(Theme.ink)
                    Text(statusDetail)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 12)
                .padding(.bottom, 8)
            }
            .paperRow()

            Section {
                row("Address", value: device.addressCIDR)
                row("Last handshake", value: Fmt.handshake(peer?.handshake ?? 0))
                row("Downloaded", value: Fmt.bytes(peer?.tx ?? 0))
                row("Uploaded", value: Fmt.bytes(peer?.rx ?? 0))
            } header: {
                PaperHeader(title: "Connection")
            }
            .paperRow()

            Section {
                QRCodeView(text: config)
                    .frame(width: 240, height: 240)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("WireGuard QR code for \(device.name)")
                Text("Scan with WireGuard")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                Text(qrFootnote)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                ConfigBox(text: config)
                HStack(spacing: 10) {
                    Button {
                        copy(config)
                    } label: {
                        Label(copied ? "Copied" : "Copy config", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(InkOutlineButtonStyle())
                    ShareLink(item: config) {
                        Label("Share config", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(InkOutlineButtonStyle())
                }
            } header: {
                PaperHeader(title: "WireGuard")
            }
            .paperRow()

            Section {
                Text("Devices that can't run WireGuard can point their HTTP or SOCKS5 proxy at:")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                CopyRow(title: "Proxy address", value: model.proxyEndpoint, caption: "HTTP + SOCKS5 (same port)")
                Text("SOCKS5 also carries UDP (UDP ASSOCIATE). Only clients on your hotspot are accepted; plain HTTP carries TCP only.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                PaperHeader(title: "Proxy")
            }
            .paperRow()

            Section {
                Button {
                    renameText = device.name
                    showingRename = true
                } label: {
                    Text("Rename")
                        .underline()
                        .foregroundStyle(Theme.ink)
                }
                Button(role: .destructive) {
                    confirmRemove = true
                } label: {
                    Text("Remove device")
                        .foregroundStyle(Theme.danger)
                }
            } footer: {
                Text("After that it can't connect. You'll need to add it again to reconnect it.")
                    .foregroundStyle(Theme.secondary)
            }
            .paperRow()
        }
        .listStyle(.grouped)
        .listSectionSpacing(.compact)
        .paperList()
        .tint(Theme.ink)
        .paperNavigationBar(device.name)
        .navigationBarBackButtonHidden(true)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                CircleIconButton("chevron.left", label: "Back") { dismiss() }
            }
        }
        .alert("Rename", isPresented: $showingRename) {
            TextField("Name", text: $renameText)
                .textInputAutocapitalization(.words)
            Button("Save") {
                if let updated = model.renameDevice(device, to: renameText) {
                    device = updated
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The new name is shown in Lanyard and traffic stats. Keys and config stay the same.")
        }
        .confirmationDialog("Remove \(device.name)?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove Device", role: .destructive) {
                model.removeDevice(device)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The device loses access right away. You'll need to add it again to reconnect it.")
        }
    }

    private var statusTitle: String {
        if connected { return "Connected" }
        if !model.running { return "Not connected" }
        if (peer?.handshake ?? 0) > 0 { return "Offline" }
        return "Waiting for device"
    }

    private var statusDetail: String {
        let handshake = Fmt.handshake(peer?.handshake ?? 0)
        if connected {
            return "\(handshake) · \(device.addressCIDR)"
        }
        if !model.running {
            return "Start sharing from the home screen to let it connect."
        }
        if (peer?.handshake ?? 0) > 0 {
            return "\(handshake) · \(device.addressCIDR)"
        }
        return "Turn on the tunnel in WireGuard on \(device.name)."
    }

    private var qrFootnote: String {
        if !model.running {
            if model.hotspot == nil {
                return "Personal Hotspot is off. This config uses the usual 172.20.10.1 endpoint; start sharing before the device connects."
            }
            return "Start sharing, then turn the tunnel on for the device."
        }
        if connected {
            return "Connected. Traffic from this device now leaves through this iPhone."
        }
        return "Ready. Turn the tunnel on for the device; if the hotspot address or port changes, show this code again."
    }

    private func row(_ title: String, value: String) -> some View {
        LabeledContent {
            Text(value)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.trailing)
        } label: {
            DashLabel(title)
        }
        .accessibilityElement(children: .combine)
    }

    private func copy(_ text: String) {
        UIPasteboard.general.string = text
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeInOut(duration: 0.2)) {
            copied = true
        }
        copyReset?.cancel()
        copyReset = Task {
            guard (try? await Task.sleep(for: .seconds(1.5))) != nil else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                copied = false
            }
        }
    }
}
