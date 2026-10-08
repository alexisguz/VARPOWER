import CoreData
import Foundation

enum AuthError: LocalizedError {
    case missingFields
    case invalidEmail
    case invalidPassword
    case emailAlreadyRegistered
    case userNotFound
    case wrongPassword

    var errorDescription: String? {
        switch self {
        case .missingFields:
            return "Completá todos los campos obligatorios."
        case .invalidEmail:
            return "El correo electrónico no es válido."
        case .invalidPassword:
            return "La contraseña debe tener al menos 8 caracteres, mayúscula, minúscula, número y símbolo."
        case .emailAlreadyRegistered:
            return "Ese correo ya está registrado."
        case .userNotFound:
            return "No existe una cuenta con ese correo."
        case .wrongPassword:
            return "La contraseña es incorrecta."
        }
    }
}

/// Implementa los criterios de aceptación de HU-001 (Registro del atleta en la aplicación)
/// y el login necesario para la Pantalla de Login (Ilustración 5).
struct AuthService {
    let context: NSManagedObjectContext

    @discardableResult
    func registrarAtleta(
        nombre: String,
        apellido: String,
        email: String,
        password: String,
        sexo: Bool,
        fechaNacimiento: Date,
        peso: Double
    ) throws -> Atleta {
        guard !nombre.isEmpty, !apellido.isEmpty, !email.isEmpty, !password.isEmpty else {
            throw AuthError.missingFields
        }
        guard ValidationService.isValidEmail(email) else {
            throw AuthError.invalidEmail
        }
        guard ValidationService.isValidPassword(password) else {
            throw AuthError.invalidPassword
        }
        if try emailExists(email) {
            throw AuthError.emailAlreadyRegistered
        }

        let atleta = Atleta(context: context)
        atleta.id = UUID()
        atleta.nombre = nombre
        atleta.apellido = apellido
        atleta.email = email.lowercased()
        atleta.passwordHash = PasswordHasher.hash(password)
        atleta.sexo = sexo
        atleta.fechaNacimiento = fechaNacimiento
        atleta.peso = peso

        try context.save()
        return atleta
    }

    func iniciarSesion(email: String, password: String) throws -> Atleta {
        guard !email.isEmpty, !password.isEmpty else {
            throw AuthError.missingFields
        }
        let request: NSFetchRequest<Atleta> = Atleta.fetchRequest()
        request.predicate = NSPredicate(format: "email ==[c] %@", email)
        request.fetchLimit = 1

        guard let atleta = try context.fetch(request).first else {
            throw AuthError.userNotFound
        }
        guard PasswordHasher.verify(password, against: atleta.passwordHash) else {
            throw AuthError.wrongPassword
        }
        return atleta
    }

    private func emailExists(_ email: String) throws -> Bool {
        let request: NSFetchRequest<Atleta> = Atleta.fetchRequest()
        request.predicate = NSPredicate(format: "email ==[c] %@", email)
        return try context.count(for: request) > 0
    }
}
