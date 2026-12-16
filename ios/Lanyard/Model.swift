import ActivityKit
import Combine
import Foundation

// MARK: - Persisted models

struct Device: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var address: String      // "10.66.66.2"
    var privateKey: String   // hex, 32 bytes; goes into the device's config
    var publicKey: String    // hex, 32 bytes; what the engine allows in
    var createdAt: Date

    var addressCIDR: String { address + "/32" }
}

struct Settings: Codable, Equatable {
    var wgPort: Int
    var proxyPort: Int
    var dns: String

    init(wgPort: Int = 51820, proxyPort: Int = 8118, dns: String = "1.1.1.1") {
        self.wgPort = wgPort
        self.proxyPort = proxyPort
        self.dns = dns
    }

    private enum CodingKeys: String, CodingKey {
        case wgPort, proxyPort, dns
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        wgPort = try container.decodeIfPresent(Int.self, forKey: .wgPort) ?? 51820
        proxyPort = try container.decodeIfPresent(Int.self, forKey: .proxyPort) ?? 8118
        dns = try container.decodeIfPresent(String.self, forKey: .dns) ?? "1.1.1.1"
    }
}

// MARK: - App model

/// Everything the UI shows and everything the engine is told. No @MainActor:
/// the app is Swift 5 mode and all calls come from the main thread (views, the
/// RunLoop timer, and LocalNetwork's main-queue callback).
final class AppModel: ObservableObject {
    @Published var running = false
    @Published var busy = false
    @Published var devices: [Device] = []
    @Published var settings = Settings()
    @Published var hotspot: String?
    @Published var errorMessage: String?
    @Published var stats: EngineStats?
    @Published var upSpeed: Double = 0
    @Published var downSpeed: Double = 0
    @Published var downHistory: [Double] = Array(repeating: 0, count: AppModel.historyLength)
    @Published var upHistory: [Double] = Array(repeating: 0, count: AppModel.historyLength)
    @Published var localNetworkDenied = false
    @Published var showAdd = false
    @Published private(set) var liveActivitiesEnabled = true

    private(set) var serverPrivateKey = ""
    private(set) var serverPublicKey = ""
    private(set) var activeHost: String?

    private let defaults: UserDefaults
    private let keepAlive = KeepAlive()
    private let localNetwork = LocalNetworkCheck()
    private var timer: Timer?
    private var lastStats: EngineStats?
    private var lastTick: Date?
    private var tickCount = 0
    private var liveActivity: Activity<LanyardActivityAttributes>?
    private var liveActivityTask: Task<Void, Never>?

    static let historyLength = 40
    private static let devicesKey = "lanyard.devices"
    private static let settingsKey = "lanyard.settings"
    private static let serverKey = "lanyard.serverPrivateKey"

    init() {
        defaults = UserDefaults.standard
        loadKeys()
        loadDevices()
        loadSettings()
        hotspot = NetworkInfo.hotspotAddress()
        localNetwork.onChange = { [weak self] denied in
            self?.localNetworkDenied = denied
        }
        liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
        let staleActivities = Activity<LanyardActivityAttributes>.activities
        if !staleActivities.isEmpty {
            Task {
                for activity in staleActivities {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
        }
    }

    // MARK: Lifecycle from the view

    func sceneBecameActive() {
        hotspot = NetworkInfo.hotspotAddress()
        localNetwork.start()
        liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
        if running {
            updateLiveActivity(force: true)
        }
    }

    func sceneWentBackground() {
        localNetwork.stop()
    }

    func toggle() {
        if running {
            stop()
        } else {
            start()
        }
    }

    func start() {
        guard !running && !busy else { return }
        errorMessage = nil
        guard (1...65535).contains(settings.wgPort), (1...65535).contains(settings.proxyPort) else {
            errorMessage = "Ports must be between 1 and 65535. Fix them in Settings."
            return
        }
        guard settings.wgPort != settings.proxyPort else {
            errorMessage = "The WireGuard and proxy ports must be different. Fix them in Settings."
            return
        }
        guard let host = NetworkInfo.hotspotAddress() else {
            hotspot = nil
            errorMessage = "Personal Hotspot is off. Turn it on in Settings (or Control Center), then tap to start."
            return
        }
        hotspot = host
        let config = EngineConfig(
            privateKey: serverPrivateKey,
            addresses: ["10.66.66.1/24"],
            hosts: [host],
            listenPort: settings.wgPort,
            proxyPort: settings.proxyPort,
            peers: enginePeers()
        )
        busy = true
        let failure = Engine.start(config)
        busy = false
        if let failure = failure {
            errorMessage = "Couldn't start sharing: \(failure)"
            return
        }
        running = true
        activeHost = host
        resetTraffic()
        keepAlive.start()
        startTimer()
        tick()
        localNetwork.start()
        startLiveActivity()
    }

    func stop(reason: String? = nil) {
        timer?.invalidate()
        timer = nil
        if running {
            Engine.stop()
        }
        let finalState = liveActivityState(running: false)
        running = false
        activeHost = nil
        keepAlive.stop()
        resetTraffic()
        endLiveActivity(with: finalState)
        errorMessage = reason
    }

    private func resetTraffic() {
        stats = nil
        lastStats = nil
        lastTick = nil
        upSpeed = 0
        downSpeed = 0
        upHistory = Array(repeating: 0, count: Self.historyLength)
        downHistory = Array(repeating: 0, count: Self.historyLength)
    }

    private func startTimer() {
        timer?.invalidate()
        let newTimer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    /// Runs once a second while sharing: updates speeds and stats, notices when
    /// the hotspot goes away, and makes sure the keep-alive sound is playing.
    private func tick() {
        guard running else { return }
        guard let current = Engine.stats() else { return }
        let now = Date()
        if let previous = lastStats, let last = lastTick {
            let elapsed = now.timeIntervalSince(last)
            if elapsed > 0.05 {
                let upBytes = current.up >= previous.up ? current.up - previous.up : 0
                let downBytes = current.down >= previous.down ? current.down - previous.down : 0
                let up = Double(upBytes) / elapsed
                let down = Double(downBytes) / elapsed
                upSpeed = up
                downSpeed = down
                upHistory.removeFirst()
                upHistory.append(up)
                downHistory.removeFirst()
                downHistory.append(down)
            }
        }
        lastStats = current
        lastTick = now
        stats = current
        tickCount += 1

        if tickCount % 2 == 0, !keepAlive.isPlaying {
            keepAlive.start()
        }
        if tickCount % 3 == 0 {
            let host = NetworkInfo.hotspotAddress()
            hotspot = host
            if host == nil {
                stop(reason: "Personal Hotspot turned off, so sharing stopped.")
                return
            }
            if host != activeHost {
                stop(reason: "The hotspot address changed, so sharing stopped. Tap to start again.")
                return
            }
        }
        updateLiveActivity()
    }

    // MARK: Live Activity

    private func liveActivityState(running activeOverride: Bool? = nil) -> LanyardActivityAttributes.ContentState {
        let active = activeOverride ?? running
        return LanyardActivityAttributes.ContentState(
            downSpeed: active ? downSpeed : 0,
            upSpeed: active ? upSpeed : 0,
            downTotal: stats?.down ?? 0,
            upTotal: stats?.up ?? 0,
            connectedDevices: active ? connectedCount : 0,
            totalDevices: devices.count,
            isRunning: active,
            updatedAt: Date()
        )
    }

    private func startLiveActivity() {
        liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
        guard liveActivitiesEnabled else { return }
        liveActivityTask?.cancel()
        liveActivityTask = nil
        let attributes = LanyardActivityAttributes(
            startedAt: Date(),
            hotspot: activeHost ?? endpointHost,
            wgEndpoint: wireGuardEndpoint,
            proxyEndpoint: proxyEndpoint
        )
        let content = ActivityContent(
            state: liveActivityState(),
            staleDate: Date().addingTimeInterval(60)
        )
        do {
            liveActivity = try Activity.request(attributes: attributes, content: content, pushType: nil)
        } catch {
            liveActivity = nil
        }
    }

    private func updateLiveActivity(force: Bool = false) {
        guard running else { return }
        guard force || tickCount % 2 == 0 else { return }
        if let activity = liveActivity {
            switch activity.activityState {
            case .active, .stale:
                pushLiveActivity(activity)
                return
            default:
                liveActivity = nil
            }
        }
        startLiveActivity()
    }

    private func pushLiveActivity(_ activity: Activity<LanyardActivityAttributes>) {
        let content = ActivityContent(
            state: liveActivityState(),
            staleDate: Date().addingTimeInterval(60)
        )
        liveActivityTask?.cancel()
        liveActivityTask = Task {
            await activity.update(content)
        }
    }

    private func endLiveActivity(with state: LanyardActivityAttributes.ContentState) {
        liveActivityTask?.cancel()
        liveActivityTask = nil
        guard let activity = liveActivity else { return }
        liveActivity = nil
        let content = ActivityContent(state: state, staleDate: nil)
        Task {
            await activity.end(content, dismissalPolicy: .immediate)
        }
    }

    // MARK: Settings

    /// Validates and saves ports/DNS. Returns an error message, or nil on success.
    func updateSettings(wgPortText: String, proxyPortText: String, dnsText: String) -> String? {
        guard !running else { return "Stop sharing before changing ports or DNS." }
        let wgText = wgPortText.trimmingCharacters(in: .whitespaces)
        let proxyText = proxyPortText.trimmingCharacters(in: .whitespaces)
        guard let wg = Int(wgText), (1...65535).contains(wg) else {
            return "WireGuard port must be a number from 1 to 65535."
        }
        guard let proxy = Int(proxyText), (1...65535).contains(proxy) else {
            return "Proxy port must be a number from 1 to 65535."
        }
        guard wg != proxy else {
            return "WireGuard and proxy ports must be different."
        }
        let dns = dnsText.trimmingCharacters(in: .whitespaces)
        if !dns.isEmpty, !NetworkInfo.isIPv4(dns) {
            return "DNS must be an IPv4 address such as 1.1.1.1, or empty."
        }
        settings = Settings(wgPort: wg, proxyPort: proxy, dns: dns)
        saveSettings()
        return nil
    }

    // MARK: Devices

    @discardableResult
    func addDevice(named rawName: String) -> Device? {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? "Device \(devices.count + 1)" : String(trimmed.prefix(40))
        guard let address = nextAddress() else {
            errorMessage = "No free tunnel addresses left. Remove a device first."
            return nil
        }
        let pair = Keys.generateKeyPair()
        let device = Device(
            id: UUID(),
            name: name,
            address: address,
            privateKey: pair.privateKeyHex,
            publicKey: pair.publicKeyHex,
            createdAt: Date()
        )
        devices.append(device)
        if running {
            if let failure = Engine.setPeers(enginePeers()) {
                devices.removeAll { $0.id == device.id }
                errorMessage = "Couldn't add the device: \(failure)"
                return nil
            }
        }
        saveDevices()
        return device
    }

    /// Renames a device. Returns the updated device, or nil if the name was
    /// empty, the device is gone, or the engine rejected the new peer list.
    @discardableResult
    func renameDevice(_ device: Device, to rawName: String) -> Device? {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let name = String(trimmed.prefix(40))
        guard let index = devices.firstIndex(where: { $0.id == device.id }) else { return nil }
        if devices[index].name == name { return devices[index] }
        let previous = devices
        devices[index].name = name
        if running {
            if let failure = Engine.setPeers(enginePeers()) {
                devices = previous
                errorMessage = "Couldn't rename the device: \(failure)"
                return nil
            }
        }
        saveDevices()
        errorMessage = nil
        return devices[index]
    }

    func removeDevice(_ device: Device) {
        let previous = devices
        devices.removeAll { $0.id == device.id }
        if running {
            if let failure = Engine.setPeers(enginePeers()) {
                devices = previous
                errorMessage = "Couldn't remove the device: \(failure)"
                return
            }
        }
        saveDevices()
    }

    /// 10.66.66.2 through 10.66.66.254, skipping addresses in use.
    private func nextAddress() -> String? {
        let used = Set(devices.map { $0.address })
        for last in 2...254 {
            let candidate = "10.66.66.\(last)"
            if !used.contains(candidate) { return candidate }
        }
        return nil
    }

    private func enginePeers() -> [EnginePeer] {
        devices.map { EnginePeer(publicKey: $0.publicKey, allowedIPs: [$0.addressCIDR], name: $0.name) }
    }

    // MARK: Stats helpers

    func peerStats(for device: Device) -> EnginePeerStats? {
        stats?.peers.first { $0.key == device.publicKey }
    }

    /// A WireGuard handshake within the last three minutes means the device is up.
    func isConnected(_ device: Device) -> Bool {
        guard running, let peer = peerStats(for: device), peer.handshake > 0 else { return false }
        return Date().timeIntervalSince1970 - Double(peer.handshake) < 180
    }

    var connectedCount: Int {
        devices.filter { isConnected($0) }.count
    }

    // MARK: Configs

    /// The address devices should use. While the hotspot is off, fall back to
    /// the address iOS always gives Personal Hotspot.
    var endpointHost: String { hotspot ?? "172.20.10.1" }

    var wireGuardEndpoint: String { "\(endpointHost):\(settings.wgPort)" }

    var proxyEndpoint: String { "\(endpointHost):\(settings.proxyPort)" }

    /// A complete WireGuard client config for one device. The QR code and the
    /// shared file both contain this text.
    func wireGuardConfig(for device: Device) -> String {
        let privateKey = Keys.base64(fromHex: device.privateKey) ?? ""
        let publicKey = Data(hexString: serverPublicKey)?.base64EncodedString() ?? ""
        var lines = [
            "[Interface]",
            "PrivateKey = \(privateKey)",
            "Address = \(device.addressCIDR)",
        ]
        if !settings.dns.isEmpty {
            lines.append("DNS = \(settings.dns)")
        }
        lines.append("MTU = 1420")
        lines.append("")
        lines.append("[Peer]")
        lines.append("PublicKey = \(publicKey)")
        lines.append("AllowedIPs = 0.0.0.0/0")
        lines.append("Endpoint = \(endpointHost):\(settings.wgPort)")
        lines.append("PersistentKeepalive = 25")
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: Persistence

    private func loadKeys() {
        if let stored = defaults.string(forKey: Self.serverKey),
           let derived = Keys.publicKeyHex(fromPrivateHex: stored) {
            serverPrivateKey = stored
            serverPublicKey = derived
            return
        }
        let pair = Keys.generateKeyPair()
        serverPrivateKey = pair.privateKeyHex
        serverPublicKey = pair.publicKeyHex
        defaults.set(pair.privateKeyHex, forKey: Self.serverKey)
    }

    private func loadDevices() {
        guard let data = defaults.data(forKey: Self.devicesKey),
              let list = try? JSONDecoder().decode([Device].self, from: data) else { return }
        devices = list
    }

    private func saveDevices() {
        guard let data = try? JSONEncoder().encode(devices) else { return }
        defaults.set(data, forKey: Self.devicesKey)
    }

    private func loadSettings() {
        guard let data = defaults.data(forKey: Self.settingsKey),
              let stored = try? JSONDecoder().decode(Settings.self, from: data) else { return }
        settings = stored
    }

    private func saveSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.settingsKey)
    }
}
