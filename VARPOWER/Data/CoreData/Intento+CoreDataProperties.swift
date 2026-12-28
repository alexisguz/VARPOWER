import Foundation
import CoreData

extension Intento {

    @nonobjc public class func fetchRequest() -> NSFetchRequest<Intento> {
        return NSFetchRequest<Intento>(entityName: "Intento")
    }

    @NSManaged public var id: UUID
    
    @NSManaged public var tipoLevantamiento: String
    
    @NSManaged public var timestamp: Date
    
    @NSManaged public var esValido: Bool
    
    @NSManaged public var reglasNoEvaluables: String?
    
    @NSManaged public var detalle: String?
    
    @NSManaged public var inicioSegundos: Double
    
    @NSManaged public var finSegundos: Double
    
    @NSManaged public var serieId: String?
    
    @NSManaged public var numeroRepeticion: Int16

    @NSManaged public var video: Video
    
    @NSManaged public var metricas: NSSet?
    
    @NSManaged public var violaciones: NSSet?

}

extension Intento {

    @objc(addMetricasObject:)
    @NSManaged public func addToMetricas(_ value: MetricaAnalisis)

    @objc(removeMetricasObject:)
    @NSManaged public func removeFromMetricas(_ value: MetricaAnalisis)

    @objc(addMetricas:)
    @NSManaged public func addToMetricas(_ values: NSSet)

    @objc(removeMetricas:)
    @NSManaged public func removeFromMetricas(_ values: NSSet)

}

extension Intento {

    @objc(addViolacionesObject:)
    @NSManaged public func addToViolaciones(_ value: Violacion)

    @objc(removeViolacionesObject:)
    @NSManaged public func removeFromViolaciones(_ value: Violacion)

    @objc(addViolaciones:)
    @NSManaged public func addToViolaciones(_ values: NSSet)

    @objc(removeViolaciones:)
    @NSManaged public func removeFromViolaciones(_ values: NSSet)

}

extension Intento {
    var noEvaluables: [ReglaIPF] {
        (reglasNoEvaluables ?? "").split(separator: ",").compactMap { ReglaIPF(rawValue: String($0)) }
    }
}

extension Intento: Identifiable {

}
