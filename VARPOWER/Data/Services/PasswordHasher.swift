import CryptoKit
import Foundation

/// NOTA IMPORTANTE:
/// El TFG especifica hashing con bcrypt (sección "Acceso al sistema"). CryptoKit,
/// el framework nativo de Apple, no incluye bcrypt. Esta clase implementa
/// SHA256 + salt aleatorio como base funcional para el prototipo.
///
/// Si querés igualar el documento al 100% para la defensa, agregá vía Swift Package
/// Manager un paquete de bcrypt (por ejemplo "https://github.com/vapor-community/bcrypt-swift")
/// y reemplazá la implementación interna manteniendo la misma interfaz pública
/// (hash(_:) / verify(_:against:)) para no tener que tocar el resto del código.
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
