import Foundation
import CoreData

extension Atleta {

    @nonobjc public class func fetchRequest() -> NSFetchRequest<Atleta> {
        return NSFetchRequest<Atleta>(entityName: "Atleta")
    }

    @NSManaged public var id: UUID

    @NSManaged public var nombre: String
    
    @NSManaged public var apellido: String
    
    @NSManaged public var email: String
    
    @NSManaged public var passwordHash: String
    
    @NSManaged public var sexo: Bool
    
    @NSManaged public var fechaNacimiento: Date
    
    @NSManaged public var peso: Double

    @NSManaged public var alturaCm: NSNumber?

    @NSManaged public var usaLibras: Bool

    @NSManaged public var usuario: String?

    @NSManaged public var bio: String?

    @NSManaged public var nacionalidad: String?

    @NSManaged public var mejorSentadillaKg: NSNumber?
    @NSManaged public var mejorPesoMuertoKg: NSNumber?
    @NSManaged public var mejorBancaKg: NSNumber?

    @NSManaged public var videos: NSSet?

}

extension Atleta {

    @objc(addVideosObject:)
    @NSManaged public func addToVideos(_ value: Video)

    @objc(removeVideosObject:)
    @NSManaged public func removeFromVideos(_ value: Video)

    @objc(addVideos:)
    @NSManaged public func addToVideos(_ values: NSSet)

    @objc(removeVideos:)
    @NSManaged public func removeFromVideos(_ values: NSSet)

}

extension Atleta: Identifiable {

}

extension Atleta {
    var alturaEnCm: Double? {
        get { alturaCm?.doubleValue }
        set { alturaCm = newValue.map { NSNumber(value: $0) } }
    }
    var mejorSentadilla: Double? {
        get { mejorSentadillaKg?.doubleValue }
        set { mejorSentadillaKg = newValue.map { NSNumber(value: $0) } }
    }
    var mejorPesoMuerto: Double? {
        get { mejorPesoMuertoKg?.doubleValue }
        set { mejorPesoMuertoKg = newValue.map { NSNumber(value: $0) } }
    }
    var mejorBanca: Double? {
        get { mejorBancaKg?.doubleValue }
        set { mejorBancaKg = newValue.map { NSNumber(value: $0) } }
    }
}
