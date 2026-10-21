import Foundation
import CoreData

/// Violación: No se mantuvo la pausa reglamentaria en el pecho durante press de banca.
/// Corresponde a ViolacionRegla.faltaPausaEnPecho.
@objc(ViolacionFaltaPausa)
public class ViolacionFaltaPausa: Violacion {

    /// Mayor tiempo continuo (en segundos) que la barra estuvo quieta tocando el pecho.
    /// Es menor que la pausa mínima exigida (0.75 s hoy; el reglamento IPF pide una pausa visible).
    @NSManaged public var tiempoReal: Double

}
