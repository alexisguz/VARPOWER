import Foundation
import CoreData

/// Violación: La cadera no descendió por debajo de la rodilla en sentadilla.
/// Corresponde a ViolacionRegla.profundidadInsuficiente.
@objc(ViolacionProfundidadInsuficiente)
public class ViolacionProfundidadInsuficiente: Violacion {

    /// Cuánto le faltó a la cadera para pasar por debajo de la rodilla en su punto más
    /// bajo, como fracción de la escala corporal (0.10 = faltó el 10% de la distancia
    /// hombro-cadera). Siempre >= 0.
    @NSManaged public var deficitProfundidad: Double
    
    @nonobjc public class func fetchRequest() -> NSFetchRequest<ViolacionProfundidadInsuficiente> {
        return NSFetchRequest<ViolacionProfundidadInsuficiente>(entityName: "ViolacionProfundidadInsuficiente")
    }

}
