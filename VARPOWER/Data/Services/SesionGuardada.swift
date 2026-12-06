import CoreData
import Foundation

/// Recuerda qué atleta tenía la sesión iniciada para no pedir el correo y la contraseña en cada apertura.
/// Solo se guarda su identificador (no es un secreto); la contraseña nunca se guarda.
nonisolated enum SesionGuardada {
    private static let clave = "varpower.atletaConSesion"

    static func guardar(_ atleta: Atleta) {
        UserDefaults.standard.set(atleta.id.uuidString, forKey: clave)
    }

    static func olvidar() {
        UserDefaults.standard.removeObject(forKey: clave)
    }

    static var hayUna: Bool { UserDefaults.standard.string(forKey: clave) != nil }

    /// El atleta de la sesión guardada, si todavía existe.
    @MainActor
    static func atleta(en contexto: NSManagedObjectContext) -> Atleta? {
        guard let texto = UserDefaults.standard.string(forKey: clave), let id = UUID(uuidString: texto) else { return nil }
        let pedido: NSFetchRequest<Atleta> = Atleta.fetchRequest()
        pedido.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        pedido.fetchLimit = 1
        return try? contexto.fetch(pedido).first
    }
}
