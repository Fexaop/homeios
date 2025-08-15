import SwiftUI

/// The Settings pane: ports and DNS, background/network notes, and About.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var wgPort = ""
    @State private var proxyPort = ""
    @State private var dns = ""
    @State private var message: String?
    @State private var saved = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                portsPanel
                whileSharingPanel
                aboutPanel
            }
            .padding(14)
        }
        .scrollIndicators(.hidden)
        .onAppear(perform: load)
        .onChange(of: model.running) { _, _ in
            load()
        }
    }

    private var portsPanel: some View {
        Panel("Ports & DNS") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    InputField(
                        title: "WireGuard port (UDP)",
                        placeholder: "51820",
                        text: $wgPort,
                        keyboard: .numberPad,
                        disabled: model.running
                    )
                    InputField(
                        title: "Proxy port (TCP)",
                        placeholder: "8118",
                        text: $proxyPort,
                        keyboard: .numberPad,
                        disabled: model.running
                    )
                }
                InputField(
                    title: "DNS for devices (optional)",
                    placeholder: "1.1.1.1",
                    text: $dns,
                    keyboard: .numbersAndPunctuation,
                    disabled: model.running
                )
                if model.running {
                    Text("Stop sharing to change these.")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.lDim)
                }
                if let message = message {
                    Text(message)
                        .font(.system(size: 11.5))
                        .foregroundStyle(saved ? Color.lGreen : Color.lRed)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !model.running {
                    Button {
                        apply()
                    } label: {
                        Text("Save").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                Text("Existing device configs keep the old values; remove and re-add a device (or edit its config) to pick up new ports or DNS.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.lFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var whileSharingPanel: some View {
        Panel("While sharing") {
            VStack(alignment: .leading, spacing: 10) {
                InfoLine(
                    icon: "wifi",
                    title: "Personal Hotspot only",
                    text: "Lanyard listens only on the hotspot address (172.20.10.x). It never accepts connections from cellular or Wi-Fi."
                )
                InfoLine(
                    icon: "waveform",
                    title: "Background audio",
                    text: "A looping silent audio clip keeps iOS from suspending Lanyard while you use other apps. It mixes with your music; iOS shows an audio indicator while it plays."
                )
                InfoLine(
                    icon: "checkmark.shield",
                    title: "Local Network access",
                    text: "Allow Local Network access when iOS asks. Without it, devices can reach Lanyard but its replies are blocked."
                )
            }
        }
    }

    private var aboutPanel: some View {
        Panel("About") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("Lanyard")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.lInk)
                    Text("0.1.0")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.lDim)
                    Spacer(minLength: 4)
                    Text("Engine \(Engine.version())")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.lDim)
                }
                Text("Free and open source: no account, no analytics, no cloud. WireGuard terminates inside the app and a userspace TCP/IP stack (gVisor) reopens each connection with the iPhone's own sockets, so shared traffic leaves the phone as the phone's own traffic.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.lDim)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Check your carrier's terms: tethering may be limited, throttled or billed, and carriers can still inspect or block traffic. Use at your own risk.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.lFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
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
