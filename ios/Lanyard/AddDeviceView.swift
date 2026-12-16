import SwiftUI
import UIKit

/// Sheet for adding a device: name it, then show its QR code and config.
struct AddDeviceView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var created: Device?

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                if let device = created {
                    DeviceSetupContent(device: device, showRemove: false)
                } else {
                    form
                }
            }
            .navigationTitle(created == nil ? "Add Device" : "Set Up \(created?.name ?? "Device")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(created == nil ? "Cancel" : "Close") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if created != nil {
                        Button("Done") {
                            dismiss()
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
        }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Panel {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Give the device a name so you can recognize it later. Lanyard generates a private key and a tunnel address for it.")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.lDim)
                            .fixedSize(horizontal: false, vertical: true)
                        InputField(
                            title: "Device Name",
                            placeholder: "e.g. Work laptop, Pixel, Switch",
                            text: $name,
                            keyboard: .default,
                            capitalize: true
                        )
                        Button {
                            create()
                        } label: {
                            Label("Create Device", systemImage: "plus.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                }
                if let message = model.errorMessage {
                    Banner(text: message)
                }
                Text("The device's private key never leaves this iPhone except inside the QR code and config you share with the device.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.lFaint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .onSubmit {
            create()
        }
    }

    private func create() {
        if let device = model.addDevice(named: name) {
            withAnimation(.snappy(duration: 0.25)) {
                created = device
            }
        }
    }
}

/// Sheet for an existing device: same setup card, plus rename and removal.
struct DeviceDetailView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var device: Device
    @State private var renameText = ""
    @State private var showingRename = false

    init(device: Device) {
        _device = State(initialValue: device)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                DeviceSetupContent(device: device, showRemove: true)
            }
            .navigationTitle(device.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Rename") {
                        renameText = device.name
                        showingRename = true
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .alert("Rename Device", isPresented: $showingRename) {
                TextField("Device Name", text: $renameText)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    if let updated = model.renameDevice(device, to: renameText) {
                        device = updated
                    }
                }
            } message: {
                Text("The new name is shown in Lanyard and traffic stats. Keys and config stay the same.")
            }
        }
    }
}

/// The setup card shared by AddDeviceView (after creating) and DeviceDetailView:
/// status, QR code, WireGuard steps, the config text, and the proxy address.
struct DeviceSetupContent: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let device: Device
    let showRemove: Bool

    @State private var copied = false
    @State private var confirmRemove = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                qrPanel
                if showRemove {
                    statusPanel
                }
                stepsPanel
                configPanel
                proxyPanel
                if showRemove {
                    Button {
                        confirmRemove = true
                    } label: {
                        Label("Remove Device", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle(color: .lRed))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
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

    // MARK: QR

    private var qrPanel: some View {
        let config = model.wireGuardConfig(for: device)
        return Panel {
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    Text(device.name)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.lInk)
                        .lineLimit(1)
                    Text(device.addressCIDR)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.lAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.lAccent.opacity(0.15)))
                    Spacer(minLength: 0)
                }
                QRCodeView(text: config)
                    .frame(width: 232, height: 232)
                    .accessibilityLabel("WireGuard QR code for \(device.name)")
                VStack(spacing: 4) {
                    Text("Scan with WireGuard")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.lInk)
                    Text(qrFootnote)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.lDim)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var qrFootnote: String {
        if !model.running {
            if model.hotspot == nil {
                return "Personal Hotspot is off. This config uses the usual 172.20.10.1 endpoint; start sharing before the device connects."
            }
            return "Start sharing, then turn the tunnel on for the device."
        }
        if model.isConnected(device) {
            return "Connected. Traffic from this device now leaves through this iPhone."
        }
        return "Ready. Turn the tunnel on for the device; if the hotspot address or port changes, show this code again."
    }

    // MARK: Status (existing devices only)

    private var statusPanel: some View {
        let peer = model.peerStats(for: device)
        return Panel("Status", systemImage: "dot.radiowaves.left.and.right") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(model.isConnected(device) ? Color.lGreen : Color.lFaint)
                        .frame(width: 8, height: 8)
                    Text(statusTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.lInk)
                    Spacer(minLength: 0)
                }
                Text(Fmt.handshake(peer?.handshake ?? 0))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.lDim)
                HStack(spacing: 16) {
                    Text("↓ \(Fmt.bytes(peer?.tx ?? 0))")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.lDim)
                    Text("↑ \(Fmt.bytes(peer?.rx ?? 0))")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.lDim)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var statusTitle: String {
        if model.isConnected(device) { return "Connected" }
        if !model.running { return "Sharing is off" }
        if (model.peerStats(for: device)?.handshake ?? 0) > 0 { return "Offline" }
        return "Waiting for device"
    }

    // MARK: Steps

    private var stepsPanel: some View {
        Panel("Connect the Device", systemImage: "list.number") {
            VStack(alignment: .leading, spacing: 12) {
                StepRow(number: "1", text: "Install WireGuard from the App Store or Play Store. It is free and open source.")
                StepRow(number: "2", text: "Tap + → Create from QR code (Android: Scan from QR code) and scan the code above.")
                StepRow(number: "3", text: "Turn the tunnel on. After a moment the device shows as Connected here.")
            }
        }
    }

    // MARK: Config text

    private var configPanel: some View {
        let config = model.wireGuardConfig(for: device)
        return Panel("WireGuard Config", systemImage: "doc.plaintext") {
            VStack(alignment: .leading, spacing: 12) {
                ScrollView(.horizontal) {
                    Text(config)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Color.lInk.opacity(0.92))
                        .textSelection(.enabled)
                        .padding(12)
                        .fixedSize(horizontal: true, vertical: true)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                )
                GlassGroup(spacing: 8) {
                    HStack(spacing: 10) {
                        Button {
                            copy(config)
                        } label: {
                            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        ShareLink(item: config) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private func copy(_ config: String) {
        UIPasteboard.general.string = config
        withAnimation(.snappy(duration: 0.2)) {
            copied = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation(.snappy(duration: 0.2)) {
                copied = false
            }
        }
    }

    // MARK: Proxy

    private var proxyPanel: some View {
        Panel("No WireGuard? Use the Proxy", systemImage: "network") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Devices that can't run WireGuard can point their HTTP or SOCKS5 proxy at:")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.lDim)
                    .fixedSize(horizontal: false, vertical: true)
                CopyRow(icon: "network", title: "HTTP + SOCKS5 (same port)", value: model.proxyEndpoint)
                Text("SOCKS5 also carries UDP (UDP ASSOCIATE). Only clients on your hotspot are accepted; plain HTTP carries TCP only.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.lFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
