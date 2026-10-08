import Foundation
import CoreData

/// Violación: La cadera no descendió por debajo de la rodilla en sentadilla.
/// Corresponde a ViolacionRegla.profundidadInsuficiente.
@objc(ViolacionProfundidadInsuficiente)
public class ViolacionProfundidadInsuficiente: Violacion {

    /// Ángulo real alcanzado entre cadera y rodilla en el punto más bajo (en grados).
    @NSManaged public var anguloReal: Double
    
    @nonobjc public class func fetchRequest() -> NSFetchRequest<ViolacionProfundidadInsuficiente> {
        return NSFetchRequest<ViolacionProfundidadInsuficiente>(entityName: "ViolacionProfundidadInsuficiente")
    }

}
