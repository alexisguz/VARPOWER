import CoreData

/// Controlador del stack de Core Data (capa de datos del diagrama de arquitectura del TFG).
/// El nombre "VARPOWER" DEBE coincidir con el nombre del archivo .xcdatamodeld.
struct PersistenceController {
    static let shared = PersistenceController()

    let container: NSPersistentContainer

    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "VARPOWER")

        if inMemory {
            container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        } else {
            // SEGURIDAD: Cifrado de datos personales (mejora post-defensa simulada).
            // NSFileProtectionComplete cifra la base de datos en disco usando el Secure Enclave.
            // Los datos solo son accesibles cuando el dispositivo está desbloqueado.
            // Cumple con requisitos de protección de datos personales (GDPR/Ley de Protección
            // de Datos Personales Argentina 25.326).
            if let storeDescription = container.persistentStoreDescriptions.first {
                storeDescription.setOption(
                    FileProtectionType.complete as NSObject,
                    forKey: NSPersistentStoreFileProtectionKey
                )
            }
        }

        container.loadPersistentStores { _, error in
            if let error = error as NSError? {
                // En un prototipo esto puede quedar como fatalError.
                // Antes de producción, reemplazar por manejo de error real (ver Análisis de Riesgos del TFG).
                fatalError("Error al cargar Core Data: \(error), \(error.userInfo)")
            }
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
    }
}
