import Foundation
import CoreData

extension Violacion {

    @nonobjc public class func fetchRequest() -> NSFetchRequest<Violacion> {
        return NSFetchRequest<Violacion>(entityName: "Violacion")
    }

    @NSManaged public var id: UUID

    @NSManaged public var intento: Intento

}

extension Violacion: Identifiable {

}
