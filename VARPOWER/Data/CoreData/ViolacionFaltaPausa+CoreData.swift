import Foundation
import CoreData

/// Violación: No se mantuvo la pausa reglamentaria en el pecho durante press de banca.
/// Corresponde a ViolacionRegla.faltaPausaEnPecho.
@objc(ViolacionFaltaPausa)
public class ViolacionFaltaPausa: Violacion {

    /// Tiempo real (en segundos) que la barra permaneció en contacto con el pecho.
    /// Debe ser >= 1 segundo según las reglas IPF.
    @NSManaged public var tiempoReal: Double

}
