import Foundation
import CoreData

/// Violación: Los glúteos se levantaron del banco durante el press de banca.
/// Corresponde a ViolacionRegla.gluteosLevantadosDelBanco.
@objc(ViolacionGluteosLevantados)
public class ViolacionGluteosLevantados: Violacion {

    /// Diferencia de altura (en puntos normalizados de Vision) entre la cadera
    /// en reposo y el punto más alto detectado durante el levantamiento.
    @NSManaged public var diferenciaAltura: Double

}
