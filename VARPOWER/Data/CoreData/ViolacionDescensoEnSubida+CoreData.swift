import Foundation
import CoreData

/// Violación: la barra bajó mientras se empujaba en el press de banca.
/// Corresponde a ViolacionRegla.descensoEnLaSubida.
@objc(ViolacionDescensoEnSubida)
public class ViolacionDescensoEnSubida: Violacion {

    /// Cuánto bajó, como fracción del recorrido del lado que más bajó.
    @NSManaged public var caida: Double

    /// `true` si ese lado es el del disco más alejado de la cámara.
    @NSManaged public var ladoLejano: Bool

}
