import Foundation
import CoreData

@objc(ViolacionDescensoEnSubida)
public class ViolacionDescensoEnSubida: Violacion {

    @NSManaged public var caida: Double

    @NSManaged public var ladoLejano: Bool

}
