import CoreData

struct PersistenceController {
    static let shared = PersistenceController()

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
            container.persistentStoreDescriptions.first?.type = NSInMemoryStoreType
        } else {
            if let storeDescription = container.persistentStoreDescriptions.first {
                storeDescription.setOption(
                    FileProtectionType.complete as NSObject,
                    forKey: NSPersistentStoreFileProtectionKey
                )
            }
        }

        container.loadPersistentStores { _, error in
            if let error = error as NSError? {
                fatalError("Error al cargar Core Data: \(error), \(error.userInfo)")
            }
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
    }
}
