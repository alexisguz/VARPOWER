import Foundation
import CoreData

extension MetricaAnalisis {

    @nonobjc public class func fetchRequest() -> NSFetchRequest<MetricaAnalisis> {
        return NSFetchRequest<MetricaAnalisis>(entityName: "MetricaAnalisis")
    }

    /// Identificador único de la métrica.
    @NSManaged public var id: UUID
    
    /// Clave que identifica el tipo de métrica.
    /// Ejemplos: "profundidad_maxima", "velocidad_pico", "tiempo_pausa", "angulo_rodilla_lockout".
    @NSManaged public var clave: String
    
    /// Valor numérico de la métrica.
    @NSManaged public var valor: Double
    
    /// Unidad de medida del valor.
    /// Ejemplos: "grados", "cm/s", "segundos", "cm".
    @NSManaged public var unidad: String

    // MARK: - Relaciones
    
    /// Intento al que pertenece esta métrica (N-a-1).
    @NSManaged public var intento: Intento

}

extension MetricaAnalisis: Identifiable {

}
