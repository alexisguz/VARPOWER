import Foundation
import CoreData

@objc(ViolacionCaidaIncontrolada)
public class ViolacionCaidaIncontrolada: Violacion {

    var alturaSobreLaCadera: Double {
        get { velocidadPico }
        set { velocidadPico = newValue }
    }

    @NSManaged public var velocidadPico: Double

}
