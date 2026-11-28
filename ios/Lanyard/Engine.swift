import Foundation
import LanyardWG

// The Go engine's C API (engine/capi/exports.go). Every string the engine
// returns is malloc'd and must be handed back with LanyardFree.

struct EnginePeer: Codable, Equatable {
    let publicKey: String
    let allowedIPs: [String]
    let name: String?
}

struct EngineConfig: Encodable {
    let privateKey: String
    let addresses: [String]
    let hosts: [String]
    let listenPort: Int
    let proxyPort: Int
    let peers: [EnginePeer]
}

struct EnginePeerStats: Decodable, Equatable {
    let key: String
    let name: String?
    let rx: UInt64
    let tx: UInt64
    let handshake: Int64
}

struct EngineStats: Decodable, Equatable {
    let up: UInt64
    let down: UInt64
    let since: Int64
    let peers: [EnginePeerStats]
    let proxy: Bool
}

enum Engine {
    /// Starts (or restarts) the WireGuard server and proxy. Returns nil on success
    /// or an error message from Go.
    static func start(_ config: EngineConfig) -> String? {
        guard let data = try? JSONEncoder().encode(config) else {
            return "couldn't encode the engine configuration"
        }
        let json = String(decoding: data, as: UTF8.self)
        let error: UnsafeMutablePointer<CChar>? = json.withCString { c in
            LanyardStart(UnsafeMutablePointer(mutating: c))
        }
        return take(error)
    }

    static func stop() {
        LanyardStop()
    }

    /// Replaces the allowed devices. Returns nil on success or an error message.
    static func setPeers(_ peers: [EnginePeer]) -> String? {
        guard let data = try? JSONEncoder().encode(["peers": peers]) else {
            return "couldn't encode the device list"
        }
        let json = String(decoding: data, as: UTF8.self)
        let error: UnsafeMutablePointer<CChar>? = json.withCString { c in
            LanyardSetPeers(UnsafeMutablePointer(mutating: c))
        }
        return take(error)
    }

    static func stats() -> EngineStats? {
        let pointer: UnsafeMutablePointer<CChar>? = LanyardStats()
        guard let json = take(pointer) else { return nil }
        return try? JSONDecoder().decode(EngineStats.self, from: Data(json.utf8))
    }

    static func version() -> String {
        let pointer: UnsafeMutablePointer<CChar>? = LanyardVersion()
        return take(pointer) ?? "0.0.0"
    }

    /// Copies a string returned by Go and frees the original. Nil stays nil.
    private static func take(_ pointer: UnsafeMutablePointer<CChar>?) -> String? {
        guard let pointer = pointer else { return nil }
        defer { LanyardFree(pointer) }
        return String(cString: pointer)
    }
}
