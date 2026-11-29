import Foundation
import CoreData

/// Violación: Los glúteos se levantaron del banco durante el press de banca.
/// Corresponde a ViolacionRegla.gluteosLevantadosDelBanco.
@objc(ViolacionGluteosLevantados)
public class ViolacionGluteosLevantados: Violacion {

    /// Cuánto subió la cadera respecto de su posición en el bloqueo inicial, como fracción del diámetro del disco.
    /// (Los intentos analizados antes de seguir la cadera lo guardaban como fracción de la distancia hombro-cadera.)
    @NSManaged public var diferenciaAltura: Double

}
