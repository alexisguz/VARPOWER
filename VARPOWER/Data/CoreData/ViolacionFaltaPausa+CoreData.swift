import Foundation
import CoreData

@objc(ViolacionFaltaPausa)
public class ViolacionFaltaPausa: Violacion {

    @NSManaged public var tiempoReal: Double

}
