import SwiftUI
import UIKit

/// Sheet for adding a device: name it, then show its QR code and config.
struct AddDeviceView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var created: Device?

    var body: some View {
        ZStack {
            Color(hex: 0x121218).ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(
                    title: created == nil ? "Add a device" : "Set up \(created?.name ?? "device")",
                    onClose: { dismiss() }
                )
                if let device = created {
                    DeviceSetupContent(device: device, showRemove: false)
                } else {
                    form
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Give the device a name so you can recognize it later. Lanyard generates a private key and a tunnel address for it.")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.lDim)
                    .fixedSize(horizontal: false, vertical: true)
                InputField(
                    title: "Device name",
                    placeholder: "e.g. Work laptop, Pixel, Switch",
                    text: $name,
                    keyboard: .default,
                    capitalize: true
                )
                Button {
                    if let device = model.addDevice(named: name) {
                        created = device
                    }
                } label: {
                    Text("Create").frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
                if let message = model.errorMessage {
                    Banner(text: message)
                }
                Text("The device's private key never leaves this iPhone except inside the QR code and config you share with the device.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.lFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .onSubmit {
            if let device = model.addDevice(named: name) {
                created = device
            }
        }
    }
}

/// Sheet for an existing device: same setup card, plus removal.
struct DeviceDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let device: Device

    var body: some View {
        ZStack {
            Color(hex: 0x121218).ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: device.name, onClose: { dismiss() })
                DeviceSetupContent(device: device, showRemove: true)
            }
        }
        .preferredColorScheme(.dark)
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
            VStack(spacing: 12) {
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
                        Text("Remove Device").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle(color: .lRed.opacity(0.85)))
                }
                Button {
                    dismiss()
                } label: {
                    Text("Done").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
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
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    Text(device.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.lInk)
                        .lineLimit(1)
                    Text(device.addressCIDR)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.lAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.lAccent.opacity(0.15)))
                    Spacer(minLength: 0)
                }
                QRCodeView(text: config)
                    .frame(width: 224, height: 224)
                    .accessibilityLabel("WireGuard QR code for \(device.name)")
                Text("Scan with WireGuard")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.lDim)
                Text(qrFootnote)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.lFaint)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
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
        return Panel("Status") {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.isConnected(device) ? Color.lGreen : Color.lFaint)
                        .frame(width: 7, height: 7)
                    Text(statusTitle)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color.lInk)
                    Spacer(minLength: 0)
                }
                Text(Fmt.handshake(peer?.handshake ?? 0))
                    .font(.system(size: 11))
                    .foregroundStyle(Color.lDim)
                HStack(spacing: 14) {
                    Text("↓ \(Fmt.bytes(peer?.tx ?? 0))")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.lDim)
                    Text("↑ \(Fmt.bytes(peer?.rx ?? 0))")
                        .font(.system(size: 11, design: .monospaced))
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
        Panel("Connect the device") {
            VStack(alignment: .leading, spacing: 9) {
                StepRow(number: "1", text: "Install WireGuard from the App Store or Play Store. It is free and open source.")
                StepRow(number: "2", text: "Tap + → Create from QR code (Android: Scan from QR code) and scan the code above.")
                StepRow(number: "3", text: "Turn the tunnel on. After a moment the device shows as Connected here.")
            }
        }
    }

    // MARK: Config text

    private var configPanel: some View {
        let config = model.wireGuardConfig(for: device)
        return Panel("WireGuard config") {
            VStack(alignment: .leading, spacing: 9) {
                ScrollView(.horizontal) {
                    Text(config)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Color.lInk.opacity(0.92))
                        .textSelection(.enabled)
                        .padding(10)
                        .fixedSize(horizontal: true, vertical: true)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black.opacity(0.3)))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.lStroke, lineWidth: 1)
                )
                HStack(spacing: 8) {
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

    private func copy(_ config: String) {
        UIPasteboard.general.string = config
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            copied = false
        }
    }

    // MARK: Proxy

    private var proxyPanel: some View {
        Panel("No WireGuard? Use the proxy") {
            VStack(alignment: .leading, spacing: 7) {
                Text("Devices that can't run WireGuard can point their HTTP or SOCKS5 proxy at:")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.lDim)
                    .fixedSize(horizontal: false, vertical: true)
                CopyRow(icon: "network", title: "HTTP + SOCKS5 (same port)", value: model.proxyEndpoint)
                Text("SOCKS5 also carries UDP (UDP ASSOCIATE). Only clients on your hotspot are accepted; plain HTTP carries TCP only.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.lFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
