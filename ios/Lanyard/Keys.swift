import CryptoKit
import Foundation

// WireGuard key helpers. Curve25519 keys are 32 raw bytes; the engine speaks
// hex and WireGuard config files speak base64.
enum Keys {
    static func generateKeyPair() -> (privateKeyHex: String, publicKeyHex: String) {
        let key = Curve25519.KeyAgreement.PrivateKey()
        return (hex(key.rawRepresentation), hex(key.publicKey.rawRepresentation))
    }

    /// Derives the public key for a stored private key (hex), or nil if the hex
    /// isn't a valid 32-byte key.
    static func publicKeyHex(fromPrivateHex hexString: String) -> String? {
        guard let data = Data(hexString: hexString), data.count == 32,
              let key = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data) else {
            return nil
        }
        return hex(key.publicKey.rawRepresentation)
    }

    static func hex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    static func base64(fromHex hexString: String) -> String? {
        guard let data = Data(hexString: hexString) else { return nil }
        return data.base64EncodedString()
    }
}

extension Data {
    /// Parses an even-length string of hex digits.
    init?(hexString: String) {
        let chars = Array(hexString.utf8)
        guard chars.count % 2 == 0 else { return nil }
        var bytes = [UInt8]()
        bytes.reserveCapacity(chars.count / 2)
        var i = 0
        while i < chars.count {
            guard let hi = Data.hexDigit(chars[i]), let lo = Data.hexDigit(chars[i + 1]) else { return nil }
            bytes.append(hi << 4 | lo)
            i += 2
        }
        self.init(bytes)
    }

    private static func hexDigit(_ c: UInt8) -> UInt8? {
        switch c {
        case 48...57: return c - 48       // 0-9
        case 65...70: return c - 55       // A-F
        case 97...102: return c - 87      // a-f
        default: return nil
        }
    }
}
