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
    
    /// Path local al archivo de video en el sistema de archivos del dispositivo.
    /// Ejemplo: "file:///var/mobile/Containers/Data/Application/.../sentadilla_001.mp4"
    @NSManaged public var urlLocal: String
    
    /// Duración total del video en segundos.
    @NSManaged public var duracionSegundos: Double
    
    /// Indica si el video ya fue analizado por el motor de reglas.
    @NSManaged public var estaAnalizado: Bool

    // MARK: - Relaciones
    
    /// Atleta dueño de este video (N-a-1).
    @NSManaged public var atleta: Atleta
    
    /// Intento de levantamiento contenido en este video (1-a-1, opcional hasta que se analice).
    @NSManaged public var intento: Intento?

}

extension Video: Identifiable {

}
