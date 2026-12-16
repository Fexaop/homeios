import SwiftUI
import UIKit

/// Sheet for adding a device, in the paper and ink style:
/// first asks WireGuard or proxy, then shows numbered steps, the QR code and the config.
struct AddDeviceView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var path: [AddRoute] = []
    @State private var created: Device?

    enum AddRoute: Hashable {
        case wireGuard, proxy
    }

    var body: some View {
        NavigationStack(path: $path) {
            choicePage
                .navigationTitle("Add a device")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        CircleIconButton("xmark", label: "Close") { dismiss() }
                    }
                }
                .paperBar()
                .navigationDestination(for: AddRoute.self) { route in
                    switch route {
                    case .wireGuard:
                        WireGuardSetupPage(
                            path: $path,
                            created: $created,
                            close: { dismiss() }
                        )
                    case .proxy:
                        ProxySetupPage(
                            path: $path,
                            close: { dismiss() }
                        )
                    }
                }
        }
        .tint(Theme.ink)
    }

    // MARK: Choice

    private var choicePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Can you install an app on the other device?")
                    .font(.system(.largeTitle, weight: .light))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 4) {
                    wayButton(
                        .wireGuard,
                        title: "Yes, install WireGuard",
                        detail: "Recommended. The app is free. Everything on it goes through Lanyard, games and calls too."
                    )
                    wayButton(
                        .proxy,
                        title: "No, use the proxy",
                        detail: "No app needed. For a TV, a console or a work laptop. Most apps go through Lanyard, some don't."
                    )
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .paperBackground()
    }

    private func wayButton(_ route: AddRoute, title: String, detail: String) -> some View {
        Button {
            path.append(route)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.title3)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.right")
                    .font(.body)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Theme.ink)
            .padding(.vertical, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - WireGuard steps

private struct WireGuardSetupPage: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var path: [AddDeviceView.AddRoute]
    @Binding var created: Device?
    let close: () -> Void

    @State private var name = ""
    @State private var copied = false
    @State private var copyReset: Task<Void, Never>?

    private var connected: Bool {
        guard let device = created else { return false }
        return model.isConnected(device)
    }

    private var stepNumber: Int? {
        if connected { return nil }
        return created == nil ? 1 : 3
    }

    private var step3Mark: StepMarkLook {
        guard created != nil else { return .later }
        return connected ? .done : .current
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                if let step = stepNumber {
                    Text("Step \(step) of 3")
                        .monoCaps()
                        .contentTransition(.numericText(value: Double(step)))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityHidden(true)
                }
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
                VStack(spacing: 0) {
                    StepRow(
                        number: 1,
                        mark: created == nil ? .current : .done,
                        lineDone: created != nil,
                        title: "Name this device"
                    ) {
                        if let device = created {
                            note("\(device.name) · \(device.addressCIDR)")
                        } else {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Give the device a name you'll recognize. Lanyard generates a private key and tunnel address for it.")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                InputField(
                                    title: "Device name",
                                    placeholder: "e.g. iPad, Work laptop",
                                    text: $name,
                                    keyboard: .default,
                                    capitalize: true
                                )
                                .onSubmit { create() }
                                Button {
                                    create()
                                } label: {
                                    Text("Create device")
                                }
                                .buttonStyle(InkCapsuleButtonStyle())
                            }
                        }
                    }
                    StepRow(
                        number: 2,
                        mark: created == nil ? .later : .done,
                        lineDone: created != nil,
                        title: "Install WireGuard on it"
                    ) {
                        Text("The app is free: App Store, Google Play, or wireguard.com/install.")
                            .font(.subheadline)
                            .foregroundStyle(created == nil ? Theme.secondary : Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    StepRow(
                        number: 3,
                        mark: step3Mark,
                        title: "Scan the code with WireGuard"
                    ) {
                        if let device = created {
                            let config = model.wireGuardConfig(for: device)
                            VStack(alignment: .leading, spacing: 14) {
                                QRCodeView(text: config)
                                    .frame(width: 240, height: 240)
                                    .frame(maxWidth: .infinity)
                                    .accessibilityLabel("WireGuard QR code for \(device.name)")
                                Text("In WireGuard, tap + and Create from QR code. On Android, tap + and Scan from QR code.")
                                    .font(.subheadline)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity)
                                note(qrFootnote(for: device))
                                ConfigBox(text: config)
                                HStack(spacing: 10) {
                                    Button {
                                        copy(config)
                                    } label: {
                                        Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                                    }
                                    .buttonStyle(InkOutlineButtonStyle())
                                    ShareLink(item: config) {
                                        Label("Share", systemImage: "square.and.arrow.up")
                                    }
                                    .buttonStyle(InkOutlineButtonStyle())
                                }
                                CopyRow(title: "Proxy address", value: model.proxyEndpoint, caption: "No WireGuard? Use the proxy")
                                Text("SOCKS5 also carries UDP (UDP ASSOCIATE). Only clients on your hotspot are accepted; plain HTTP carries TCP only.")
                                    .font(.footnote)
                                    .foregroundStyle(Theme.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        } else {
                            note("The code shows up here once the device has a name.")
                        }
                    }
                }
                if connected {
                    connectedEnd
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .animation(PaperMotion.change(reduceMotion: reduceMotion), value: created)
            .animation(PaperMotion.change(reduceMotion: reduceMotion), value: connected)
            .animation(PaperMotion.change(reduceMotion: reduceMotion), value: model.localNetworkDenied)
        }
        .paperBackground()
        .safeAreaInset(edge: .bottom) {
            if connected {
                Button {
                    close()
                } label: {
                    Text("Done")
                }
                .buttonStyle(InkCapsuleButtonStyle())
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
                .background(Theme.paper)
            }
        }
        .navigationTitle("Use WireGuard")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                CircleIconButton("chevron.left", label: "Back") {
                    if !path.isEmpty { path.removeLast() }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                CircleIconButton("xmark", label: "Close") { close() }
            }
        }
        .paperBar()
        .onDisappear { copyReset?.cancel() }
    }

    private var connectedEnd: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Circle()
                    .fill(Theme.live)
                    .frame(width: 12, height: 12)
                    .accessibilityHidden(true)
                Text("Connected")
                    .font(.system(.largeTitle, weight: .light))
            }
            Text("It uses this iPhone's data now.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func qrFootnote(for device: Device) -> String {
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

    private func create() {
        if let device = model.addDevice(named: name) {
            model.errorMessage = nil
            withAnimation(PaperMotion.change(reduceMotion: reduceMotion)) {
                created = device
            }
        }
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

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Proxy steps

private struct ProxySetupPage: View {
    @EnvironmentObject private var model: AppModel
    @Binding var path: [AddDeviceView.AddRoute]
    let close: () -> Void

    private var hotspotOn: Bool { model.hotspot != nil }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Text("Step \(hotspotOn ? 2 : 1) of 2")
                    .monoCaps()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                    StepRow(
                        number: 1,
                        mark: hotspotOn ? .done : .current,
                        lineDone: hotspotOn,
                        title: "Join this iPhone's hotspot"
                    ) {
                        if hotspotOn {
                            note("The hotspot is on. Join it on the new device too.")
                        } else {
                            Text("Turn on Personal Hotspot, then join it from the other device. The usual hotspot address is 172.20.10.1.")
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    StepRow(
                        number: 2,
                        mark: hotspotOn ? .current : .later,
                        title: "Set the proxy on the device"
                    ) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("In the device's Wi-Fi settings, set the proxy to:")
                                .font(.subheadline)
                                .foregroundStyle(hotspotOn ? Theme.ink : Theme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            CopyRow(title: "Server", value: model.endpointHost)
                            CopyRow(title: "Port", value: String(model.settings.proxyPort))
                            Text("HTTP and SOCKS5 share this port. SOCKS5 also carries UDP (UDP ASSOCIATE). Only clients on your hotspot are accepted; plain HTTP carries TCP only.")
                                .font(.footnote)
                                .foregroundStyle(Theme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .paperBackground()
        .navigationTitle("Use the proxy")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                CircleIconButton("chevron.left", label: "Back") {
                    if !path.isEmpty { path.removeLast() }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                CircleIconButton("xmark", label: "Close") { close() }
            }
        }
        .paperBar()
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
