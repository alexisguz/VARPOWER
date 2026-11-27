import Foundation
import CoreData

/// Violación: el atleta soltó la barra de las manos antes de devolverla a la plataforma (peso muerto).
/// Corresponde a ViolacionRegla.barraSoltada.
@objc(ViolacionCaidaIncontrolada)
public class ViolacionCaidaIncontrolada: Violacion {

    /// Cuánto llegaron las muñecas por encima de la cadera, en escalas corporales.
    ///
    /// Se guarda en el atributo `velocidadPico` del modelo (nombre heredado de la regla anterior, que medía
    /// velocidad): renombrarlo exige una versión nueva del modelo y una migración de la base ya instalada.
    var alturaSobreLaCadera: Double {
        get { velocidadPico }
        set { velocidadPico = newValue }
    }

    @NSManaged public var velocidadPico: Double

}
