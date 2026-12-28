import Foundation
import CoreData

extension Video {

    @nonobjc public class func fetchRequest() -> NSFetchRequest<Video> {
        return NSFetchRequest<Video>(entityName: "Video")
    }

    @NSManaged public var id: UUID
    
    @NSManaged public var fechaCaptura: Date
    
    @NSManaged public var urlLocal: String
    
    @NSManaged public var duracionSegundos: Double
    
    @NSManaged public var estaAnalizado: Bool

    @NSManaged public var pesoKg: NSNumber?

    @NSManaged public var atleta: Atleta
    
    @NSManaged public var intento: Intento?

}

extension Video: Identifiable {

    var pesoEnKilos: Double? {
        get { pesoKg?.doubleValue }
        set { pesoKg = newValue.map { NSNumber(value: $0) } }
    }

}
