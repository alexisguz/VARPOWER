import CoreData
import Foundation

/// Ejemplo de uso del modelo Core Data completo.
/// Este servicio muestra cómo persistir el resultado del motor de reglas.
struct AnalisisService {
    let context: NSManagedObjectContext
    
    /// Persiste el resultado del análisis de un video.
    ///
    /// - Parameters:
    ///   - resultado: El resultado devuelto por el motor de reglas (dominio puro).
    ///   - video: La entidad Video que se analizó.
    ///   - tipo: El tipo de levantamiento detectado.
    ///   - inicioSegundos: Inicio del intento dentro del video (0 si se analizó desde el principio).
    ///   - finSegundos: Fin del intento dentro del video (la duración total si no se indica).
    /// - Throws: Error de Core Data si falla la persistencia.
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
        // 1. Crear la entidad Intento
        let entity = NSEntityDescription.entity(forEntityName: "Intento", in: context)!
        let intento = Intento(entity: entity, insertInto: context)
        intento.id = UUID()
        intento.tipoLevantamiento = tipo.rawValue
        intento.timestamp = Date()
        intento.esValido = resultado.esValido
        // Distingue un intento "incompleto" (no válido, pero sin faltas) de uno nulo.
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
        
        // 2. Persistir las violaciones usando el mapper
        ViolacionMapper.persistirViolaciones(
            resultado.violaciones,
            context: context,
            intento: intento
        )
        
        // 3. Métricas: por ahora, la velocidad de la barra (solo si se marcó el disco).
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
        
        // 4. Marcar el video como analizado
        video.estaAnalizado = true
        
        // 5. Guardar el contexto
        try context.save()
    }
    
    /// Recupera todos los intentos de un atleta, ordenados por fecha.
    ///
    /// - Parameter atleta: El atleta cuyos intentos queremos recuperar.
    /// - Returns: Array de intentos ordenados del más reciente al más antiguo.
    /// - Throws: Error de Core Data si falla el fetch.
    func obtenerIntentos(de atleta: VARPOWER.Atleta) throws -> [Intento] {
        let request = Intento.fetchRequest()
        request.predicate = NSPredicate(format: "video.atleta == %@", atleta)
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Intento.timestamp, ascending: false)]
        return try context.fetch(request)
    }
    
    /// Obtiene las violaciones del dominio para un intento.
    ///
    /// - Parameter intento: El intento cuyas violaciones queremos recuperar.
    /// - Returns: Array de casos del enum ViolacionRegla.
    func obtenerViolaciones(de intento: Intento) -> [ViolacionRegla] {
        return ViolacionMapper.violacionesDeDominio(intento.violaciones)
    }
    
    /// Query avanzada: Obtener todos los intentos de sentadilla con profundidad insuficiente.
    /// Este tipo de query SQL nativa es la ventaja de la Opción B.
    ///
    /// - Parameter atleta: El atleta a analizar.
    /// - Returns: Array de intentos con profundidad insuficiente.
    /// - Throws: Error de Core Data si falla el fetch.
    func intentosConProfundidadInsuficiente(de atleta: VARPOWER.Atleta) throws -> [Intento] {
        // Se consulta la subclase directamente: "@type" no es un keypath válido en Core Data.
        let request: NSFetchRequest<ViolacionProfundidadInsuficiente> = NSFetchRequest(entityName: "ViolacionProfundidadInsuficiente")
        request.predicate = NSPredicate(
            format: "intento.video.atleta == %@ AND intento.tipoLevantamiento == %@",
            atleta,
            TipoLevantamiento.sentadilla.rawValue
        )
        let intentos = Set(try context.fetch(request).map { $0.intento })
        return intentos.sorted { $0.timestamp > $1.timestamp }
    }
    
    /// Query estadística: Calcular el déficit de profundidad promedio en sentadillas con profundidad insuficiente.
    /// Ejemplo de análisis estadístico que solo es posible con la Opción B.
    ///
    /// - Parameter atleta: El atleta a analizar.
    /// - Returns: El déficit promedio (fracción de la escala corporal), o nil si no hay datos.
    /// - Throws: Error de Core Data si falla el fetch.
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
