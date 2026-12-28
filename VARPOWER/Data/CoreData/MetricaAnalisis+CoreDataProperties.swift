import Foundation
import CoreData

extension MetricaAnalisis {

    @nonobjc public class func fetchRequest() -> NSFetchRequest<MetricaAnalisis> {
        return NSFetchRequest<MetricaAnalisis>(entityName: "MetricaAnalisis")
    }

    @NSManaged public var id: UUID
    
    @NSManaged public var clave: String
    
    @NSManaged public var valor: Double
    
    @NSManaged public var unidad: String

    @NSManaged public var intento: Intento

}

extension MetricaAnalisis: Identifiable {

}
