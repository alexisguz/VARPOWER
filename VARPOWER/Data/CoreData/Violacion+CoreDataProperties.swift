import Foundation
import CoreData

extension Violacion {

    @nonobjc public class func fetchRequest() -> NSFetchRequest<Violacion> {
        return NSFetchRequest<Violacion>(entityName: "Violacion")
    }

    /// Identificador único de la violación.
    @NSManaged public var id: UUID

    // MARK: - Relaciones
    
    /// Intento al que pertenece esta violación (N-a-1).
    @NSManaged public var intento: Intento

}

extension Violacion: Identifiable {

}
