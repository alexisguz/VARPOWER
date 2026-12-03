import Foundation
import CoreData

extension Video {

    @nonobjc public class func fetchRequest() -> NSFetchRequest<Video> {
        return NSFetchRequest<Video>(entityName: "Video")
    }

    /// Identificador único del video.
    @NSManaged public var id: UUID
    
    /// Fecha y hora en que se grabó o importó el video.
    @NSManaged public var fechaCaptura: Date
    
    /// Nombre del archivo de video dentro de la carpeta de videos de la app (NO la ruta completa).
    /// Ejemplo: "3F2B1C0E-....mov". La ruta real se resuelve con `VideoService.urlDelArchivo(de:)`,
    /// porque el contenedor de la app puede cambiar de ruta entre actualizaciones.
    @NSManaged public var urlLocal: String
    
    /// Duración total del video en segundos.
    @NSManaged public var duracionSegundos: Double
    
    /// Indica si el video ya fue analizado por el motor de reglas.
    @NSManaged public var estaAnalizado: Bool

    /// Kilos que el atleta intentó levantar. nil en los videos importados antes de que se pidiera el dato.
    @NSManaged public var pesoKg: NSNumber?

    // MARK: - Relaciones
    
    /// Atleta dueño de este video (N-a-1).
    @NSManaged public var atleta: Atleta
    
    /// Intento de levantamiento contenido en este video (1-a-1, opcional hasta que se analice).
    @NSManaged public var intento: Intento?

}

extension Video: Identifiable {

    var pesoEnKilos: Double? {
        get { pesoKg?.doubleValue }
        set { pesoKg = newValue.map { NSNumber(value: $0) } }
    }

}
