import Foundation
import CoreData

/// Violación: Las rodillas no se extendieron completamente en el lockout del peso muerto.
/// Corresponde a ViolacionRegla.rodillaNoExtendida.
@objc(ViolacionRodillaNoExtendida)
public class ViolacionRodillaNoExtendida: Violacion {

    /// Ángulo real de la rodilla (en grados) en el punto de máxima extensión de cadera.
    /// Debe ser >= 170° según las reglas IPF.
    @NSManaged public var anguloReal: Double

}
