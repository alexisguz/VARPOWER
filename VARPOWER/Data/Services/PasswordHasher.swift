import CryptoKit
import Foundation

enum PasswordHasher {
    static func hash(_ password: String) -> String {
        let salt = UUID().uuidString
        let combined = salt + password
        let digest = SHA256.hash(data: Data(combined.utf8))
        let hashHex = digest.compactMap { String(format: "%02x", $0) }.joined()
        return "\(salt)$\(hashHex)"
    }

    static func verify(_ password: String, against storedHash: String) -> Bool {
        let parts = storedHash.split(separator: "$")
        guard parts.count == 2 else { return false }
        let salt = String(parts[0])
        let expectedHex = String(parts[1])
        let combined = salt + password
        let digest = SHA256.hash(data: Data(combined.utf8))
        let hashHex = digest.compactMap { String(format: "%02x", $0) }.joined()
        return hashHex == expectedHex
    }
}
