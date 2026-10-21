import CoreData

/// Controlador del stack de Core Data (capa de datos del diagrama de arquitectura del TFG).
/// El nombre "VARPOWER" DEBE coincidir con el nombre del archivo .xcdatamodeld.
struct PersistenceController {
    static let shared = PersistenceController()

    /// El modelo se carga UNA sola vez. Si cada contenedor cargara su propia copia, las
    /// clases manuales (Atleta, Video...) quedarían asociadas a varias descripciones de
    /// entidad y Core Data se vuelve inestable (típico al crear varios contenedores en tests).
    private static let model: NSManagedObjectModel = {
        guard let url = Bundle.main.url(forResource: "VARPOWER", withExtension: "momd"),
              let model = NSManagedObjectModel(contentsOf: url) else {
            fatalError("No se pudo cargar el modelo de Core Data VARPOWER")
        }
        return model
    }()

    let container: NSPersistentContainer

    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "VARPOWER", managedObjectModel: Self.model)

        if inMemory {
            // Store en memoria propio de cada contenedor. Con "/dev/null" varios contenedores
            // (ej. tests en paralelo) terminan compartiendo el mismo almacén.
            container.persistentStoreDescriptions.first?.type = NSInMemoryStoreType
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
