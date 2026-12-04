import CoreData
import Foundation

enum AuthError: LocalizedError {
    case missingFields
    case invalidEmail
    case invalidPassword
    case emailAlreadyRegistered
    case invalidUsername
    case usernameAlreadyTaken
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
        case .invalidUsername:
            return "El nombre de usuario no cumple los requisitos."
        case .usernameAlreadyTaken:
            return "Ese nombre de usuario ya está en uso."
        case .userNotFound:
            return "No existe una cuenta con ese correo."
        case .wrongPassword:
            return "La contraseña es incorrecta."
        }
    }
}

/// Los datos del perfil que el atleta puede omitir al registrarse. Los pesos van siempre en kilos.
struct PerfilDelAtleta: Equatable {
    var alturaCm: Double?
    var usaLibras = false
    var usuario: String?
    var bio: String?
    var nacionalidad: String?
    var mejorSentadillaKg: Double?
    var mejorPesoMuertoKg: Double?
    var mejorBancaKg: Double?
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
        peso: Double,
        perfil: PerfilDelAtleta = PerfilDelAtleta()
    ) throws -> Atleta {
        let nombre = ValidationService.conInicialEnMayuscula(nombre)
        let apellido = ValidationService.conInicialEnMayuscula(apellido)
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombre.isEmpty, !apellido.isEmpty, !email.isEmpty, !password.isEmpty else {
            throw AuthError.missingFields
        }
        guard ValidationService.isValidEmail(email) else {
            throw AuthError.invalidEmail
        }
        guard ValidationService.isValidPassword(password) else {
            throw AuthError.invalidPassword
        }
        if try correoYaRegistrado(email) {
            throw AuthError.emailAlreadyRegistered
        }
        let usuario = perfil.usuario?.trimmingCharacters(in: .whitespacesAndNewlines).nilSiVacio
        if let usuario {
            guard ValidationService.isValidUsername(usuario) else { throw AuthError.invalidUsername }
            if try usuarioYaRegistrado(usuario) { throw AuthError.usernameAlreadyTaken }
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
        atleta.alturaEnCm = perfil.alturaCm
        atleta.usaLibras = perfil.usaLibras
        atleta.usuario = usuario
        atleta.bio = perfil.bio?.trimmingCharacters(in: .whitespacesAndNewlines).nilSiVacio
        atleta.nacionalidad = perfil.nacionalidad
        atleta.mejorSentadilla = perfil.mejorSentadillaKg
        atleta.mejorPesoMuerto = perfil.mejorPesoMuertoKg
        atleta.mejorBanca = perfil.mejorBancaKg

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

    /// Si ya hay una cuenta con ese correo (sin distinguir mayúsculas).
    func correoYaRegistrado(_ email: String) throws -> Bool {
        let request: NSFetchRequest<Atleta> = Atleta.fetchRequest()
        request.predicate = NSPredicate(format: "email ==[c] %@", email.trimmingCharacters(in: .whitespacesAndNewlines))
        return try context.count(for: request) > 0
    }

    /// Si ya hay una cuenta con ese nombre de usuario (sin distinguir mayúsculas).
    func usuarioYaRegistrado(_ usuario: String) throws -> Bool {
        let request: NSFetchRequest<Atleta> = Atleta.fetchRequest()
        request.predicate = NSPredicate(format: "usuario ==[c] %@", usuario)
        return try context.count(for: request) > 0
    }
}

private extension String {
    var nilSiVacio: String? { isEmpty ? nil : self }
}
