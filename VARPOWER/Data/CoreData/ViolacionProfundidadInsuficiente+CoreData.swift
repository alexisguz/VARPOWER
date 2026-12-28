import Foundation
import CoreData

@objc(ViolacionProfundidadInsuficiente)
public class ViolacionProfundidadInsuficiente: Violacion {

    @NSManaged public var deficitProfundidad: Double
    
    @nonobjc public class func fetchRequest() -> NSFetchRequest<ViolacionProfundidadInsuficiente> {
        return NSFetchRequest<ViolacionProfundidadInsuficiente>(entityName: "ViolacionProfundidadInsuficiente")
    }

}
