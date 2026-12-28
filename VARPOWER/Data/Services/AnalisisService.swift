import CoreData
import Foundation

struct AnalisisService {
    let context: NSManagedObjectContext
    
    func guardarAnalisis(
        resultado: ResultadoValidacion,
        video: Video,
        tipo: TipoLevantamiento,
        inicioSegundos: Double = 0,
        finSegundos: Double? = nil,
        repeticionesDetectadas: Int = 1,
        ascensoCompleto: Bool = true,
        velocidad: VelocidadDelLevantamiento? = nil
    ) throws {
        let entity = NSEntityDescription.entity(forEntityName: "Intento", in: context)!
        let intento = Intento(entity: entity, insertInto: context)
        intento.id = UUID()
        intento.tipoLevantamiento = tipo.rawValue
        intento.timestamp = Date()
        intento.esValido = resultado.esValido
        let sinEvaluar = resultado.reglasNoEvaluables.map(\.rawValue)
        intento.reglasNoEvaluables = sinEvaluar.isEmpty ? nil : sinEvaluar.joined(separator: ",")
        intento.detalle = DetalleDelResultado(
            resultado,
            repeticionesDetectadas: repeticionesDetectadas,
            ascensoCompleto: ascensoCompleto
        ).comoTexto()
        intento.inicioSegundos = inicioSegundos
        intento.finSegundos = finSegundos ?? video.duracionSegundos
        intento.video = video
        
        ViolacionMapper.persistirViolaciones(
            resultado.violaciones,
            context: context,
            intento: intento
        )
        
        if let velocidad {
            for medicion in ClaveDeMetrica.mediciones(de: velocidad) {
                let metrica = MetricaAnalisis(entity: NSEntityDescription.entity(forEntityName: "MetricaAnalisis", in: context)!, insertInto: context)
                metrica.id = UUID()
                metrica.clave = medicion.clave.rawValue
                metrica.valor = medicion.valor
                metrica.unidad = medicion.clave.unidad
                metrica.intento = intento
            }
        }
        
        video.estaAnalizado = true
        
        try context.save()
    }
    
    func obtenerIntentos(de atleta: VARPOWER.Atleta) throws -> [Intento] {
        let request = Intento.fetchRequest()
        request.predicate = NSPredicate(format: "video.atleta == %@", atleta)
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Intento.timestamp, ascending: false)]
        return try context.fetch(request)
    }
    
    func obtenerViolaciones(de intento: Intento) -> [ViolacionRegla] {
        return ViolacionMapper.violacionesDeDominio(intento.violaciones)
    }
    
    func intentosConProfundidadInsuficiente(de atleta: VARPOWER.Atleta) throws -> [Intento] {
        let request: NSFetchRequest<ViolacionProfundidadInsuficiente> = NSFetchRequest(entityName: "ViolacionProfundidadInsuficiente")
        request.predicate = NSPredicate(
            format: "intento.video.atleta == %@ AND intento.tipoLevantamiento == %@",
            atleta,
            TipoLevantamiento.sentadilla.rawValue
        )
        let intentos = Set(try context.fetch(request).map { $0.intento })
        return intentos.sorted { $0.timestamp > $1.timestamp }
    }
    
    func deficitPromedioEnProfundidadInsuficiente(de atleta: VARPOWER.Atleta) throws -> Double? {
        let request: NSFetchRequest<ViolacionProfundidadInsuficiente> = NSFetchRequest(entityName: "ViolacionProfundidadInsuficiente")
        request.predicate = NSPredicate(
            format: "intento.video.atleta == %@ AND intento.tipoLevantamiento == %@",
            atleta,
            TipoLevantamiento.sentadilla.rawValue
        )
        
        let violaciones = try context.fetch(request)
        guard !violaciones.isEmpty else { return nil }
        
        let suma = violaciones.reduce(0.0) { $0 + $1.deficitProfundidad }
        return suma / Double(violaciones.count)
    }
}
