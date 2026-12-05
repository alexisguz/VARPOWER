import CoreData
import Foundation

enum ErrorDeAnalisis: LocalizedError, Equatable {
    case archivoNoEncontrado
    case personaNoDetectada
    case datosInsuficientes
    case movimientoNoDetectado(TipoLevantamiento)
    case ascensoIncompleto
    /// Vision perdió de vista al atleta (o la barra) durante el levantamiento.
    case senalInterrumpida(TipoLevantamiento)
    /// La banca necesita que el atleta marque los discos y la cadera.
    case faltanMarcas

    var errorDescription: String? {
        switch self {
        case .archivoNoEncontrado:
            return "No se encontró el archivo del video."
        case .personaNoDetectada:
            return "No se detectó a un atleta en el video. Probá con buena iluminación, de cuerpo entero y con la cámara de costado."
        case .datosInsuficientes:
            return "No se pudieron medir todas las articulaciones necesarias. Probá con un ángulo lateral donde se vea el cuerpo completo."
        case .movimientoNoDetectado(let tipo):
            return "No se detectó un levantamiento de \(tipo.nombre.lowercased()) en el video. Revisá que hayas elegido el levantamiento correcto y que el movimiento se vea completo."
        case .ascensoIncompleto:
            return "El video (o el tramo que recortaste) termina antes de que completes el levantamiento. Tiene que incluir hasta que terminás de subir."
        case .faltanMarcas:
            return "Para analizar un press de banca hay que marcar los discos y la cadera en el video."
        case .senalInterrumpida(.pressBanca):
            return "Durante el levantamiento se perdió el disco cercano por más de medio segundo. Volvé a marcarlo, o grabá de modo que nada lo tape."
        case .senalInterrumpida(let tipo):
            let que = tipo == .sentadilla ? "la cadera" : "la barra y las muñecas"
            return "Durante el levantamiento la cámara pierde de vista \(que) por más de medio segundo, y así no se puede medir con confianza. Probá con otro ángulo, de modo que ningún disco, rack u otra persona tape al atleta."
        }
    }
}

/// Lo que devuelve el análisis: el veredicto del motor y qué tramo del video se analizó.
struct ResultadoDelAnalisis {
    let validacion: ResultadoValidacion
    let segmento: SegmentoDeIntento
    let duracionDelVideo: TimeInterval
    /// El recorte que eligió el atleta; nil = todo el video.
    var rango: ClosedRange<TimeInterval>? = nil
    /// La velocidad de la barra en la subida; nil si no se marcó el disco o no se pudo medir.
    var velocidad: VelocidadDelLevantamiento? = nil
}

/// Caso de uso completo: video guardado → Vision → motor de reglas → Core Data.
struct AnalizarVideoService {
    let context: NSManagedObjectContext
    let videoService: VideoService
    let extractor: any ExtractorDePoses
    /// Dónde se guardan las posiciones detectadas, para la pantalla de análisis visual.
    let almacenDePoses: AlmacenDePoses

    /// Sigue en el video lo que el atleta marca en la banca.
    let seguidor: any SeguidorDeBanca
    /// Dónde se guarda ese seguimiento, para la pantalla de análisis visual.
    let almacenDeBanca: AlmacenDeBanca
    /// Dónde se guarda el seguimiento del disco en la sentadilla y el peso muerto (el barpath y la velocidad).
    let almacenDeDisco: AlmacenDeBanca

    /// Cuadros por segundo con que se sigue el disco. La velocidad se mide sobre ese seguimiento: con 60 fps
    /// (los que graba la app) hay el doble de puntos que con 30 y la velocidad pico sale más fiel.
    static let fpsDelSeguimiento: Double = 60

    /// Mínimo de cuadros con persona para que el análisis tenga sentido.
    static let cuadrosMinimosConPersona = 5
    /// Mínima fracción de cuadros analizados donde tiene que aparecer el atleta.
    static let proporcionMinimaConPersona = 0.5

    init(
        context: NSManagedObjectContext,
        videoService: VideoService? = nil,
        extractor: (any ExtractorDePoses)? = nil,
        seguidor: (any SeguidorDeBanca)? = nil
    ) {
        self.context = context
        self.videoService = videoService ?? VideoService(context: context)
        self.extractor = extractor ?? ExtractorVision()
        self.almacenDePoses = AlmacenDePoses(directorio: self.videoService.directorio)
        self.seguidor = seguidor ?? SeguidorVision()
        self.almacenDeBanca = AlmacenDeBanca(directorio: self.videoService.directorio)
        self.almacenDeDisco = AlmacenDeBanca.deDisco(directorio: self.videoService.directorio)
    }

    /// Analiza un video ya importado y guarda el resultado como `Intento`.
    /// Si el video ya estaba analizado, el análisis anterior se reemplaza.
    ///
    /// El video NO necesita estar recortado: se detecta solo dónde empieza y termina el levantamiento
    /// (`segmentar`), y las reglas se aplican únicamente a ese tramo.
    ///
    /// - Parameters:
    ///   - rango: Segundos del video donde buscar el levantamiento (por ejemplo, el recorte manual
    ///     del atleta). Si es nil se busca en todo el video.
    ///   - disco: El disco que el atleta marcó (solo `discoCercano`). Con él se sigue la barra y se mide la velocidad;
    ///     sin él (o si no se pudo seguir) el análisis sale igual, sin barpath ni velocidad.
    /// - Throws: `ErrorDeAnalisis` si el video no sirve para analizar (no se guarda nada en ese caso).
    @discardableResult
    func analizar(
        _ video: Video,
        tipo: TipoLevantamiento,
        fpsMaximo: Double = 30,
        rango: ClosedRange<TimeInterval>? = nil,
        disco: MarcasDeBanca? = nil
    ) async throws -> ResultadoDelAnalisis {
        guard tipo != .pressBanca else { throw ErrorDeAnalisis.faltanMarcas }
        let archivo = try archivoExistente(de: video)

        // El extractor analiza solo el rango pedido, así que "¿apareció el atleta?" se mide dentro de lo
        // que el atleta eligió y no sobre partes del video que ya descartó (acomodar la cámara, etc.).
        let extraccion = try await extractor.extraer(de: archivo, fpsMaximo: fpsMaximo, rango: rango)
        // Se guardan siempre, incluso si el análisis se rechaza más abajo: sirven justamente para ver POR QUÉ
        // no se pudo analizar. Si no se pueden guardar, el análisis sigue igual.
        try? almacenDePoses.guardar(extraccion, rango: rango, para: video.id)
        // El visor muestra el último análisis: si antes se había analizado como banca, eso ya no corresponde.
        almacenDeBanca.eliminar(para: video.id)
        almacenDeDisco.eliminar(para: video.id)   // el del análisis anterior ya no corresponde
        guard extraccion.cuadrosConPersona >= Self.cuadrosMinimosConPersona,
              extraccion.proporcionConPersona >= Self.proporcionMinimaConPersona else {
            throw ErrorDeAnalisis.personaNoDetectada
        }

        let fotogramas = TraductorDePose.fotogramas(de: extraccion)
        let evaluacion: EvaluacionDeIntento
        switch evaluarIntento(tipo, secuencia: fotogramas, rango: rango) {
        case .success(let encontrada): evaluacion = encontrada
        case .failure(let error): throw Self.errorDeAnalisis(error, tipo: tipo)
        }
        // El disco se sigue DESPUÉS de saber que el video sirve: si se rechaza, no se pierde tiempo siguiéndolo.
        let velocidad = await seguirElDisco(disco, tipo: tipo, evaluacion: evaluacion, archivo: archivo, video: video, rango: rango)
        return try guardar(evaluacion.validacion, segmento: evaluacion.segmento, video: video, tipo: tipo, rango: rango, velocidad: velocidad)
    }

    /// Analiza un press de banca siguiendo lo que el atleta marcó en un cuadro del video.
    ///
    /// Se analiza desde el cuadro marcado (ahí la barra tiene que estar todavía arriba) hasta el final del video
    /// o del recorte.
    ///
    /// - Parameter rango: El recorte manual del atleta; nil = todo el video. El cuadro marcado tiene que estar
    ///   dentro: de eso se encarga la pantalla de marcado, así que acá solo importa dónde termina.
    @discardableResult
    func analizarBanca(
        _ video: Video,
        marcas: MarcasDeBanca,
        fpsMaximo: Double = AnalizarVideoService.fpsDelSeguimiento,
        rango: ClosedRange<TimeInterval>? = nil
    ) async throws -> ResultadoDelAnalisis {
        let archivo = try archivoExistente(de: video)
        let seguimiento = try await seguidor.seguir(en: archivo, marcas: marcas, hasta: rango?.upperBound, fpsMaximo: fpsMaximo)
        // Se guarda aunque el análisis se rechace: sirve para ver por qué.
        let guardado = BancaGuardada(marcas: marcas, seguimiento: seguimiento, rangoAnalizado: rango.map { [$0.lowerBound, $0.upperBound] })
        try? almacenDeBanca.guardar(guardado, para: video.id)
        almacenDePoses.eliminar(para: video.id)
        almacenDeDisco.eliminar(para: video.id)

        let evaluacion: EvaluacionDeBanca
        switch evaluarBanca(seguimiento) {
        case .success(let encontrada): evaluacion = encontrada
        case .failure(let error): throw Self.errorDeAnalisis(error, tipo: .pressBanca)
        }
        let velocidad = MedidorDeVelocidad.medir(
            .pressBanca,
            posiciones: seguimiento.discoCercano,
            diametro: seguimiento.diametroDelDisco,
            tramo: evaluacion.segmento.inicio...evaluacion.segmento.fin
        )
        return try guardar(evaluacion.validacion, segmento: evaluacion.segmento, video: video, tipo: .pressBanca, rango: rango, velocidad: velocidad)
    }

    // MARK: - Comunes

    static func errorDeAnalisis(_ error: ErrorDeEvaluacion, tipo: TipoLevantamiento) -> ErrorDeAnalisis {
        switch error {
        case .segmentacion(.datosInsuficientes): return .datosInsuficientes
        case .segmentacion(.recorridoInsuficiente): return .movimientoNoDetectado(tipo)
        case .segmentacion(.ascensoIncompleto): return .ascensoIncompleto
        case .senalInterrumpida: return .senalInterrumpida(tipo)
        }
    }

    private func archivoExistente(de video: Video) throws -> URL {
        let archivo = videoService.urlDelArchivo(de: video)
        guard FileManager.default.fileExists(atPath: archivo.path) else {
            throw ErrorDeAnalisis.archivoNoEncontrado
        }
        return archivo
    }

    /// Sigue el disco que marcó el atleta y mide la velocidad de la barra. Nunca hace fallar el análisis: sin
    /// disco, o si Vision lo pierde, simplemente no hay barpath ni velocidad (y se borra lo que hubiera de antes).
    private func seguirElDisco(
        _ disco: MarcasDeBanca?,
        tipo: TipoLevantamiento,
        evaluacion: EvaluacionDeIntento,
        archivo: URL,
        video: Video,
        rango: ClosedRange<TimeInterval>?
    ) async -> VelocidadDelLevantamiento? {
        almacenDeDisco.eliminar(para: video.id)
        guard let disco, evaluacion.suelta == nil else { return nil }
        let marcas = MarcasDeBanca(tiempo: disco.tiempo, discoCercano: disco.discoCercano)
        guard let seguimiento = try? await seguidor.seguir(en: archivo, marcas: marcas, hasta: rango?.upperBound, fpsMaximo: Self.fpsDelSeguimiento),
              seguimiento.discoCercano.count > 1 else { return nil }
        let guardado = BancaGuardada(marcas: marcas, seguimiento: seguimiento, rangoAnalizado: rango.map { [$0.lowerBound, $0.upperBound] })
        try? almacenDeDisco.guardar(guardado, para: video.id)
        let segmento = evaluacion.segmento
        return MedidorDeVelocidad.medir(
            tipo,
            posiciones: seguimiento.discoCercano,
            diametro: seguimiento.diametroDelDisco,
            tramo: segmento.inicio...segmento.fin
        )
    }

    private func guardar(
        _ resultado: ResultadoValidacion,
        segmento: SegmentoDeIntento,
        video: Video,
        tipo: TipoLevantamiento,
        rango: ClosedRange<TimeInterval>?,
        velocidad: VelocidadDelLevantamiento? = nil
    ) throws -> ResultadoDelAnalisis {
        // Si no se pudo medir NINGUNA regla no hay nada que guardar. Si se midió alguna, se guarda: las otras quedan
        // como "no evaluables" y el intento no se declara válido.
        guard !resultado.nadaSePudoMedir else { throw ErrorDeAnalisis.datosInsuficientes }

        do {
            if let previo = video.intento { context.delete(previo) }
            try AnalisisService(context: context).guardarAnalisis(
                resultado: resultado,
                video: video,
                tipo: tipo,
                inicioSegundos: segmento.inicio,
                finSegundos: segmento.fin,
                repeticionesDetectadas: segmento.repeticionesDetectadas,
                ascensoCompleto: segmento.ascensoCompleto,
                velocidad: velocidad
            )
        } catch {
            context.rollback()
            throw error
        }
        return ResultadoDelAnalisis(validacion: resultado, segmento: segmento, duracionDelVideo: video.duracionSegundos, rango: rango, velocidad: velocidad)
    }
}
