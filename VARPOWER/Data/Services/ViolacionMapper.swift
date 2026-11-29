import CoreData
import Foundation

/// Mapper bidireccional entre ViolacionRegla (enum del dominio puro)
/// y las entidades de Core Data (Violacion y sus 7 subclases).
///
/// Implementa el patrón de persistencia para enums con valores asociados
/// usando herencia de entidades en Core Data (Table-Per-Hierarchy).
enum ViolacionMapper {
    
    // MARK: - Dominio → Core Data
    
    /// Convierte un caso del enum ViolacionRegla a la entidad de Core Data correspondiente.
    ///
    /// - Parameters:
    ///   - violacion: El caso del enum del dominio.
    ///   - context: El contexto de Core Data donde se creará la entidad.
    ///   - intento: La entidad Intento a la que pertenece esta violación.
    /// - Returns: Una instancia de la subclase concreta de Violacion, o nil si es .datosInsuficientes
    ///            (este caso no debería ocurrir en un intento válido analizado).
    static func toManagedObject(
        _ violacion: ViolacionRegla,
        context: NSManagedObjectContext,
        intento: Intento
    ) -> Violacion? {
        switch violacion {
        case .datosInsuficientes:
            // Este caso representa un error en la captura/análisis, no una violación de reglas.
            // No lo persistimos como violación porque el intento completo debería marcarse
            // como no analizable.
            return nil
            
        case .profundidadInsuficiente(let deficit):
            let entity = NSEntityDescription.entity(forEntityName: "ViolacionProfundidadInsuficiente", in: context)!
            let v = ViolacionProfundidadInsuficiente(entity: entity, insertInto: context)
            v.id = UUID()
            v.deficitProfundidad = deficit
            v.intento = intento
            return v
            
        case .reboteEnFondo:
            let entity = NSEntityDescription.entity(forEntityName: "ViolacionReboteEnFondo", in: context)!
            let v = ViolacionReboteEnFondo(entity: entity, insertInto: context)
            v.id = UUID()
            v.intento = intento
            return v
            
        case .gluteosDespegados(let diferenciaAltura):
            let entity = NSEntityDescription.entity(forEntityName: "ViolacionGluteosLevantados", in: context)!
            let v = ViolacionGluteosLevantados(entity: entity, insertInto: context)
            v.id = UUID()
            v.diferenciaAltura = diferenciaAltura
            v.intento = intento
            return v
            
        case .sinPausaEnPecho(let tiempoReal):
            let entity = NSEntityDescription.entity(forEntityName: "ViolacionFaltaPausa", in: context)!
            let v = ViolacionFaltaPausa(entity: entity, insertInto: context)
            v.id = UUID()
            v.tiempoReal = tiempoReal
            v.intento = intento
            return v
            
        case .descensoEnLaSubida(let caida, let ladoLejano):
            let entity = NSEntityDescription.entity(forEntityName: "ViolacionDescensoEnSubida", in: context)!
            let v = ViolacionDescensoEnSubida(entity: entity, insertInto: context)
            v.id = UUID()
            v.caida = caida
            v.ladoLejano = ladoLejano
            v.intento = intento
            return v
            
        case .bloqueoIncompleto(let angulo):
            let entity = NSEntityDescription.entity(forEntityName: "ViolacionRodillaNoExtendida", in: context)!
            let v = ViolacionRodillaNoExtendida(entity: entity, insertInto: context)
            v.id = UUID()
            v.anguloReal = angulo
            v.intento = intento
            return v
            
        case .barraSoltada(let altura):
            let entity = NSEntityDescription.entity(forEntityName: "ViolacionCaidaIncontrolada", in: context)!
            let v = ViolacionCaidaIncontrolada(entity: entity, insertInto: context)
            v.id = UUID()
            v.alturaSobreLaCadera = altura
            v.intento = intento
            return v
        }
    }
    
    // MARK: - Core Data → Dominio
    
    /// Convierte una entidad de Core Data al caso correspondiente del enum ViolacionRegla.
    ///
    /// - Parameter violacion: La entidad de Core Data (debe ser una de las 7 subclases concretas).
    /// - Returns: El caso del enum del dominio, o nil si el tipo no es reconocido.
    static func toDomain(_ violacion: Violacion) -> ViolacionRegla? {
        switch violacion {
        case let v as ViolacionProfundidadInsuficiente:
            return .profundidadInsuficiente(deficit: v.deficitProfundidad)
            
        case is ViolacionReboteEnFondo:
            return .reboteEnFondo
            
        case let v as ViolacionGluteosLevantados:
            return .gluteosDespegados(diferenciaAltura: v.diferenciaAltura)
            
        case let v as ViolacionFaltaPausa:
            return .sinPausaEnPecho(tiempoReal: v.tiempoReal)
            
        case let v as ViolacionDescensoEnSubida:
            return .descensoEnLaSubida(caida: v.caida, ladoLejano: v.ladoLejano)
            
        case let v as ViolacionRodillaNoExtendida:
            return .bloqueoIncompleto(anguloDetectado: v.anguloReal)
            
        case let v as ViolacionCaidaIncontrolada:
            return .barraSoltada(alturaSobreLaCadera: v.alturaSobreLaCadera)
            
        default:
            // Caso imposible si el modelo de Core Data está bien configurado.
            // En producción, loggear este error.
            return nil
        }
    }
    
    // MARK: - Helpers
    
    /// Convierte un array de ViolacionRegla a entidades de Core Data y las asocia al intento.
    ///
    /// - Parameters:
    ///   - violaciones: Array de casos del enum del dominio.
    ///   - context: Contexto de Core Data.
    ///   - intento: Entidad Intento a la que pertenecen las violaciones.
    static func persistirViolaciones(
        _ violaciones: [ViolacionRegla],
        context: NSManagedObjectContext,
        intento: Intento
    ) {
        for violacion in violaciones {
            // Filtramos .datosInsuficientes que retorna nil
            if let _ = toManagedObject(violacion, context: context, intento: intento) {
                // La violación se creó y asoció automáticamente al intento
            }
        }
    }
    
    /// Convierte un NSSet de violaciones de Core Data a un array de ViolacionRegla.
    ///
    /// - Parameter violacionesCD: NSSet obtenido de la relación `intento.violaciones`.
    /// - Returns: Array de casos del enum del dominio (filtra los casos nil).
    static func violacionesDeDominio(_ violacionesCD: NSSet?) -> [ViolacionRegla] {
        guard let violaciones = violacionesCD as? Set<Violacion> else { return [] }
        return violaciones.compactMap { toDomain($0) }
    }
}
