import Foundation
import CoreData

/// Violación: La barra se dejó caer de forma incontrolada durante el descenso en peso muerto.
/// Corresponde a ViolacionRegla.caídaIncontrolada.
@objc(ViolacionCaidaIncontrolada)
public class ViolacionCaidaIncontrolada: Violacion {

    /// Velocidad pico de la barra en el tramo final, en escalas corporales por segundo
    /// (distancia hombro-cadera por segundo). Se considera pérdida de control si supera 3.0.
    @NSManaged public var velocidadPico: Double

}
