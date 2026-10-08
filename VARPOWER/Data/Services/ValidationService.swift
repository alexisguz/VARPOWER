import Foundation

/// Reglas de validación usadas en HU-001 (Registro del atleta) y en el login.
enum ValidationService {
    static func isValidEmail(_ email: String) -> Bool {
        let regex = "^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$"
        return NSPredicate(format: "SELF MATCHES %@", regex).evaluate(with: email)
    }

    /// Regla tomada de la sección "Acceso al sistema" del TFG:
    /// mínimo 8 caracteres, mayúscula, minúscula, número y carácter especial.
    /// (Ajustar acá si en la defensa se define usar la variante de 10 caracteres).
    static func isValidPassword(_ password: String) -> Bool {
        guard password.count >= 8 else { return false }
        let hasUpper = password.range(of: "[A-Z]", options: .regularExpression) != nil
        let hasLower = password.range(of: "[a-z]", options: .regularExpression) != nil
        let hasNumber = password.range(of: "[0-9]", options: .regularExpression) != nil
        let hasSpecial = password.range(of: "[^A-Za-z0-9]", options: .regularExpression) != nil
        return hasUpper && hasLower && hasNumber && hasSpecial
    }
}
