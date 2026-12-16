import SwiftUI
import UIKit

/// The Settings sheet, opened with the ellipsis on the home screen.
/// Paper and ink: plain rows on the paper, one short line under a setting that needs it,
/// and each section's long help behind an (i).
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wgPort = ""
    @State private var proxyPort = ""
    @State private var dns = ""
    @State private var message: String?
    @State private var saved = false
    @State private var helpShown: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                PaperTitle("Settings")
                portsSection
                if let message {
                    Section {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: saved ? "checkmark.circle" : "exclamationmark.triangle")
                                .font(.subheadline)
                                .accessibilityHidden(true)
                            Text(message)
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(saved ? Theme.secondary : Theme.danger)
                    }
                    .paperRow()
                }
                if !model.running {
                    Section {
                        Button {
                            apply()
                        } label: {
                            Text("Save changes")
                        }
                        .buttonStyle(InkCapsuleButtonStyle())
                    }
                    .paperRow()
                }
                sharingSection
                aboutSection
            }
            .listStyle(.grouped)
            .listSectionSpacing(.compact)
            .paperList()
            .tint(Theme.ink)
            .animation(PaperMotion.change(reduceMotion: reduceMotion), value: model.running)
            .paperNavigationBar("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("Lanyard")
                        .monoCaps()
                        .fixedSize()
                        .accessibilityHidden(true)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    CircleIconButton("xmark", label: "Close") { dismiss() }
                }
            }
            .onAppear(perform: load)
            .onChange(of: model.running) { _, _ in
                load()
            }
        }
    }

    // MARK: Sections

    private var portsSection: some View {
        Section {
            helpText(Self.portsHelp, id: "settings.ports.footer")
            fieldRow(
                "WireGuard port",
                note: "UDP port WireGuard listens on.",
                text: $wgPort,
                keyboard: .numberPad
            )
            fieldRow(
                "Proxy port",
                note: "HTTP and SOCKS5 share this port.",
                text: $proxyPort,
                keyboard: .numberPad
            )
            fieldRow(
                "DNS",
                note: "Asked by the devices; leave empty for none.",
                text: $dns,
                keyboard: .numbersAndPunctuation
            )
            if model.running {
                Text("Stop sharing to change these.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        } header: {
            header("Ports & DNS", help: "settings.ports.footer", info: "settings.ports")
        }
        .animation(PaperMotion.change(reduceMotion: reduceMotion), value: model.running)
        .paperRow()
    }

    static let portsHelp = "Existing device configs keep the old values; remove and re-add a device (or edit its config) to pick up new ports or DNS."

    private var sharingSection: some View {
        Section {
            helpText(Self.sharingHelp, id: "settings.sharing.footer")
            row("Hotspot only", value: "On")
            row("Background audio", value: "On")
            row("Live Activity", value: model.liveActivitiesEnabled ? "On" : "Off")
            row("Local Network access", value: model.localNetworkDenied ? "Off" : "Allowed")
        } header: {
            header("While sharing", help: "settings.sharing.footer", info: "settings.sharing")
        }
        .animation(PaperMotion.change(reduceMotion: reduceMotion), value: model.liveActivitiesEnabled)
        .paperRow()
    }

    static var sharingHelp: String {
        "Lanyard listens only on the hotspot address (172.20.10.x). It never accepts connections from cellular or Wi-Fi.\n\nA looping silent audio clip keeps iOS from suspending Lanyard while you use other apps. It mixes with your music; iOS shows an audio indicator while it plays.\n\nWhile sharing, a small Live Activity shows whether Lanyard is on, on the Lock Screen and in the Dynamic Island. If Live Activities are turned off for Lanyard in iOS Settings, sharing still works but the Live Activity is hidden.\n\nAllow Local Network access when iOS asks. Without it, devices can reach Lanyard but its replies are blocked."
    }

    private var aboutSection: some View {
        Section {
            row("Version", value: "\(appVersion) · Engine \(Engine.version())")
            Text("Free and open source: no account, no analytics, no cloud. WireGuard terminates inside the app and a userspace TCP/IP stack (gVisor) reopens each connection with the iPhone's own sockets, so shared traffic leaves the phone as the phone's own traffic.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Check your carrier's terms: tethering may be limited, throttled or billed, and carriers can still inspect or block traffic. Use at your own risk.")
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } header: {
            PaperHeader(title: "About Lanyard")
        }
        .paperRow()
    }

    // MARK: Rows

    private func header(_ title: String, help id: String? = nil, info: String = "") -> PaperHeader {
        guard let id else { return PaperHeader(title: title) }
        let shown = Binding { helpShown.contains(id) } set: { on in
            if on { helpShown.insert(id) } else { helpShown.remove(id) }
        }
        return PaperHeader(title: title, help: shown, id: info)
    }

    @ViewBuilder private func helpText(_ text: String, id: String) -> some View {
        if helpShown.contains(id) {
            PaperHelp(text: text, id: id)
        }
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

    private func fieldRow(
        _ title: String,
        note: String,
        text: Binding<String>,
        keyboard: UIKeyboardType
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            DashLabel(title, note: note)
            Spacer(minLength: 8)
            TextField("", text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .tint(Theme.ink)
                .frame(width: 112)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background { Theme.box }
                .disabled(model.running)
                .opacity(model.running ? 0.45 : 1)
                .accessibilityLabel(title)
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.3.0"
    }

    private func load() {
        wgPort = String(model.settings.wgPort)
        proxyPort = String(model.settings.proxyPort)
        dns = model.settings.dns
        if model.running {
            message = nil
            saved = false
        }
    }

    private func apply() {
        if let failure = model.updateSettings(wgPortText: wgPort, proxyPortText: proxyPort, dnsText: dns) {
            message = failure
            saved = false
        } else {
            wgPort = String(model.settings.wgPort)
            proxyPort = String(model.settings.proxyPort)
            dns = model.settings.dns
            message = "Saved. New device configs use these values."
            saved = true
        }
    }
}
