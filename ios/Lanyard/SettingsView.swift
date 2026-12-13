import SwiftUI

/// The Settings screen: native grouped form for ports and DNS, sharing notes,
/// and About.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var wgPort = ""
    @State private var proxyPort = ""
    @State private var dns = ""
    @State private var message: String?
    @State private var saved = false

    var body: some View {
        ZStack {
            AppBackground()
            Form {
                Section {
                    LabeledContent("WireGuard Port") {
                        TextField("51820", text: $wgPort)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .disabled(model.running)
                    }
                    LabeledContent("Proxy Port") {
                        TextField("8118", text: $proxyPort)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .disabled(model.running)
                    }
                    LabeledContent("DNS") {
                        TextField("1.1.1.1", text: $dns)
                            .keyboardType(.numbersAndPunctuation)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .disabled(model.running)
                    }
                    if model.running {
                        Label("Stop sharing to change these.", systemImage: "info.circle")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.lDim)
                    }
                } header: {
                    Label("Ports & DNS", systemImage: "network")
                } footer: {
                    Text("Existing device configs keep the old values; remove and re-add a device (or edit its config) to pick up new ports or DNS.")
                }

                if let message = message {
                    Section {
                        Label(message, systemImage: saved ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(saved ? Color.lGreen : Color.lRed)
                    }
                }

                if !model.running {
                    Section {
                        Button {
                            apply()
                        } label: {
                            Text("Save Changes")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                        .listRowBackground(Color.clear)
                    }
                }

                Section {
                    InfoLine(
                        icon: "wifi",
                        title: "Personal Hotspot Only",
                        text: "Lanyard listens only on the hotspot address (172.20.10.x). It never accepts connections from cellular or Wi-Fi."
                    )
                    InfoLine(
                        icon: "waveform",
                        title: "Background Audio",
                        text: "A looping silent audio clip keeps iOS from suspending Lanyard while you use other apps. It mixes with your music; iOS shows an audio indicator while it plays."
                    )
                    InfoLine(
                        icon: model.liveActivitiesEnabled ? "bell.badge" : "bell.slash",
                        title: model.liveActivitiesEnabled ? "Live Activity" : "Live Activity Off",
                        text: model.liveActivitiesEnabled
                            ? "While sharing, a Live Activity shows current download and upload speeds on the Lock Screen and in the Dynamic Island."
                            : "Live Activities are turned off for Lanyard in iOS Settings. Sharing still works, but the Lock Screen and Dynamic Island speed display is hidden."
                    )
                    InfoLine(
                        icon: "checkmark.shield",
                        title: "Local Network Access",
                        text: "Allow Local Network access when iOS asks. Without it, devices can reach Lanyard but its replies are blocked."
                    )
                } header: {
                    Label("While Sharing", systemImage: "antenna.radiowaves.left.and.right")
                }

                Section {
                    LabeledContent("Version") {
                        Text("\(appVersion) · Engine \(Engine.version())")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(Color.lDim)
                    }
                    Text("Free and open source: no account, no analytics, no cloud. WireGuard terminates inside the app and a userspace TCP/IP stack (gVisor) reopens each connection with the iPhone's own sockets, so shared traffic leaves the phone as the phone's own traffic.")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.lDim)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Check your carrier's terms: tethering may be limited, throttled or billed, and carriers can still inspect or block traffic. Use at your own risk.")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.lFaint)
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Label("About Lanyard", systemImage: "info.circle")
                }
            }
            .scrollContentBackground(.hidden)
            .listStyle(.insetGrouped)
        }
        .navigationTitle("Settings")
        .onAppear(perform: load)
        .onChange(of: model.running) { _, _ in
            load()
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0"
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
