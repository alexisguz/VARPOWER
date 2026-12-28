import CoreData
import Foundation

enum ViolacionMapper {
    
    static func toManagedObject(
        _ violacion: ViolacionRegla,
        context: NSManagedObjectContext,
        intento: Intento
    ) -> Violacion? {
        switch violacion {
        case .datosInsuficientes:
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
            return nil
        }
    }
    
    static func persistirViolaciones(
        _ violaciones: [ViolacionRegla],
        context: NSManagedObjectContext,
        intento: Intento
    ) {
        for violacion in violaciones {
            if let _ = toManagedObject(violacion, context: context, intento: intento) {
            }
        }
    }
    
    static func violacionesDeDominio(_ violacionesCD: NSSet?) -> [ViolacionRegla] {
        guard let violaciones = violacionesCD as? Set<Violacion> else { return [] }
        return violaciones.compactMap { toDomain($0) }
    }
}
