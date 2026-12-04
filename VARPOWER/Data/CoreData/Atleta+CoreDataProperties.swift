import Foundation
import CoreData

extension Atleta {

    @nonobjc public class func fetchRequest() -> NSFetchRequest<Atleta> {
        return NSFetchRequest<Atleta>(entityName: "Atleta")
    }

    /// Identificador único.
    @NSManaged public var id: UUID

    /// Nombre del atleta.
    @NSManaged public var nombre: String
    
    /// Apellido del atleta.
    @NSManaged public var apellido: String
    
    /// Email (usado como identificador único para login).
    @NSManaged public var email: String
    
    /// Hash SHA256 de la contraseña (nunca se guarda en texto plano).
    @NSManaged public var passwordHash: String
    
    /// Sexo del atleta: false = hombre, true = mujer.
    /// Usado para categorización en competencias IPF.
    @NSManaged public var sexo: Bool
    
    /// Fecha de nacimiento (para calcular edad y categoría).
    @NSManaged public var fechaNacimiento: Date
    
    /// Peso corporal en kilogramos (para categorización por peso).
    @NSManaged public var peso: Double

    // MARK: - Perfil opcional (se completa al registrarse y se puede omitir)

    /// Altura en centímetros.
    @NSManaged public var alturaCm: NSNumber?

    /// true si el atleta eligió libras como unidad (todo se guarda en kilos igual).
    @NSManaged public var usaLibras: Bool

    /// Nombre de usuario, sin la arroba.
    @NSManaged public var usuario: String?

    /// Presentación breve.
    @NSManaged public var bio: String?

    /// Código de país ISO 3166-1 alfa-2 (por ejemplo "AR").
    @NSManaged public var nacionalidad: String?

    /// Mejores levantamientos de una repetición, en kilos.
    @NSManaged public var mejorSentadillaKg: NSNumber?
    @NSManaged public var mejorPesoMuertoKg: NSNumber?
    @NSManaged public var mejorBancaKg: NSNumber?

    // MARK: - Relaciones
    
    /// Videos grabados/importados por este atleta (1-a-N).
    @NSManaged public var videos: NSSet?

}

// MARK: - Generated accessors for videos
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
