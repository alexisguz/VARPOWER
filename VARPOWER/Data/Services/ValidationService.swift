import Foundation

/// Reglas de validación usadas en HU-001 (Registro del atleta) y en el login.
nonisolated enum ValidationService {
    static func isValidEmail(_ email: String) -> Bool {
        let regex = "^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$"
        return NSPredicate(format: "SELF MATCHES %@", regex).evaluate(with: email)
    }

    /// Un requisito de un campo, para mostrarlo en una lista que se va tildando mientras se escribe.
    struct Requisito: Identifiable, Equatable {
        let texto: String
        let cumplido: Bool
        var id: String { texto }
    }

    /// Regla tomada de la sección "Acceso al sistema" del TFG:
    /// mínimo 8 caracteres, mayúscula, minúscula, número y carácter especial.
    /// (Ajustar acá si en la defensa se define usar la variante de 10 caracteres).
    static func requisitosDeContraseña(_ password: String) -> [Requisito] {
        [
            Requisito(texto: "Al menos 8 caracteres", cumplido: password.count >= 8),
            Requisito(texto: "Una mayúscula", cumplido: password.range(of: "[A-Z]", options: .regularExpression) != nil),
            Requisito(texto: "Una minúscula", cumplido: password.range(of: "[a-z]", options: .regularExpression) != nil),
            Requisito(texto: "Un número", cumplido: password.range(of: "[0-9]", options: .regularExpression) != nil),
            Requisito(texto: "Un símbolo", cumplido: password.range(of: "[^A-Za-z0-9]", options: .regularExpression) != nil)
        ]
    }

    static func isValidPassword(_ password: String) -> Bool {
        requisitosDeContraseña(password).allSatisfy(\.cumplido)
    }

    static let largoMinimoDeUsuario = 3
    static let largoMaximoDeUsuario = 30

    /// Nombre de usuario (sin la arroba): 3 a 30 caracteres, solo letras, números y guion bajo.
    static func requisitosDeUsuario(_ usuario: String) -> [Requisito] {
        let soloPermitidos = !usuario.isEmpty && usuario.range(of: "^[A-Za-z0-9_]+$", options: .regularExpression) != nil
        return [
            Requisito(texto: "Al menos \(largoMinimoDeUsuario) caracteres", cumplido: usuario.count >= largoMinimoDeUsuario),
            Requisito(texto: "Máximo \(largoMaximoDeUsuario) caracteres", cumplido: usuario.count <= largoMaximoDeUsuario),
            Requisito(texto: "Solo letras, números y guion bajo", cumplido: soloPermitidos)
        ]
    }

    static func isValidUsername(_ usuario: String) -> Bool {
        requisitosDeUsuario(usuario).allSatisfy(\.cumplido)
    }

    /// Pone en mayúscula la primera letra del texto y deja el resto como está ("de la Cruz" → "De la Cruz",
    /// "McDonald" se respeta). También saca los espacios de los extremos.
    static func conInicialEnMayuscula(_ texto: String) -> String {
        let limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        return limpio.prefix(1).uppercased() + limpio.dropFirst()
    }
}
