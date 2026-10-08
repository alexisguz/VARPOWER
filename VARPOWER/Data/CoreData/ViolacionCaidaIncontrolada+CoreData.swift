import Foundation
import CoreData

/// Violación: La barra se dejó caer de forma incontrolada durante el descenso en peso muerto.
/// Corresponde a ViolacionRegla.caídaIncontrolada.
@objc(ViolacionCaidaIncontrolada)
public class ViolacionCaidaIncontrolada: Violacion {

    /// Velocidad pico detectada (en puntos/segundo de Vision) durante el descenso.
    /// Un valor muy alto indica pérdida de control.
    @NSManaged public var velocidadPico: Double

}
