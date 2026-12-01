import Foundation
import CoreData

extension Intento {

    @nonobjc public class func fetchRequest() -> NSFetchRequest<Intento> {
        return NSFetchRequest<Intento>(entityName: "Intento")
    }

    /// Identificador único del intento.
    @NSManaged public var id: UUID
    
    /// Tipo de levantamiento: "sentadilla", "banca", o "pesoMuerto".
    /// Corresponde al rawValue de TipoLevantamiento.
    @NSManaged public var tipoLevantamiento: String
    
    /// Fecha y hora en que se realizó el análisis.
    @NSManaged public var timestamp: Date
    
    /// Resultado final del análisis: true si el intento es válido según las reglas IPF.
    @NSManaged public var esValido: Bool
    
    /// Reglas que no se pudieron medir (rawValue de `ReglaIPF`, separados por comas). nil si se midieron todas.
    @NSManaged public var reglasNoEvaluables: String?
    
    /// El estado de cada regla y los avisos del análisis, en JSON (ver `DetalleDelResultado`). nil en los análisis
    /// anteriores a la versión 3 del modelo: de ellos no se sabe qué reglas se cumplieron.
    @NSManaged public var detalle: String?
    
    /// Segundo del video donde comienza el intento (para futuras optimizaciones de segmentación).
    @NSManaged public var inicioSegundos: Double
    
    /// Segundo del video donde termina el intento.
    @NSManaged public var finSegundos: Double
    
    /// Identificador de serie (opcional, para entrenamientos con múltiples series).
    @NSManaged public var serieId: String?
    
    /// Número de repetición dentro de una serie (opcional).
    @NSManaged public var numeroRepeticion: Int16

    // MARK: - Relaciones
    
    /// Video que contiene este intento (1-a-1).
    @NSManaged public var video: Video
    
    /// Métricas calculadas durante el análisis (1-a-N).
    @NSManaged public var metricas: NSSet?
    
    /// Violaciones detectadas por el motor de reglas (1-a-N).
    @NSManaged public var violaciones: NSSet?

}

// MARK: - Generated accessors for metricas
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

// MARK: - Generated accessors for violaciones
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
