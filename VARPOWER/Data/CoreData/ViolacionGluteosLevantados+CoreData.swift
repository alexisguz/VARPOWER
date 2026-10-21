import Foundation
import CoreData

/// Violación: Los glúteos se levantaron del banco durante el press de banca.
/// Corresponde a ViolacionRegla.gluteosLevantadosDelBanco.
@objc(ViolacionGluteosLevantados)
public class ViolacionGluteosLevantados: Violacion {

    /// Mayor desplazamiento de la cadera respecto a su posición inicial (apoyada),
    /// como fracción de la escala corporal. Se considera violación si supera 0.10.
    @NSManaged public var diferenciaAltura: Double

}
