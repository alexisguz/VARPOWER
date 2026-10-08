import Foundation
import CoreData

/// Entidad base abstracta para todas las violaciones de reglas IPF.
/// Implementa el patrón de herencia de Core Data (Table-Per-Hierarchy).
/// Las subclases concretas representan cada caso del enum ViolacionRegla.
@objc(Violacion)
public class Violacion: NSManagedObject {
    
}
