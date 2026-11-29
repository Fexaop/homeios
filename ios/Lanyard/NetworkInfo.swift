import Darwin
import Foundation

enum NetworkInfo {
    /// The iPhone's Personal Hotspot address, or nil when the hotspot is off.
    ///
    /// iOS puts the hotspot on a bridge interface (usually bridge100) with an
    /// address in 172.20.10.0/28. Matching both the bridge name and the subnet
    /// keeps other bridges, Wi-Fi (en0) and cellular (pdp_ip0) out, so Lanyard
    /// only ever listens on the hotspot.
    static func hotspotAddress() -> String? {
        var found: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = cursor {
            defer { cursor = cur.pointee.ifa_next }
            let flags = cur.pointee.ifa_flags
            guard (flags & UInt32(IFF_UP)) != 0, (flags & UInt32(IFF_LOOPBACK)) == 0 else { continue }
            guard let sa = cur.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: cur.pointee.ifa_name)
            guard name.hasPrefix("bridge") else { continue }
            let ip = numericHost(sa)
            if ip.hasPrefix("172.20.10.") {
                found.append(ip)
            }
        }
        return found.first
    }

    private static func numericHost(_ sa: UnsafePointer<sockaddr>) -> String {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let length = socklen_t(sa.pointee.sa_len)
        let result = getnameinfo(sa, length, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
        guard result == 0 else { return "" }
        return String(cString: host)
    }

    /// True for dotted-quad IPv4 strings like "1.1.1.1".
    static func isIPv4(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        for part in parts {
            guard !part.isEmpty, part.count <= 3 else { return false }
            guard part.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { return false }
            guard let value = Int(part), (0...255).contains(value) else { return false }
        }
        return true
    }
}
