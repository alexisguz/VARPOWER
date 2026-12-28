import CoreData
import Foundation

enum ErrorDeAnalisis: LocalizedError, Equatable {
    case archivoNoEncontrado
    case personaNoDetectada
    case datosInsuficientes
    case movimientoNoDetectado(TipoLevantamiento)
    case ascensoIncompleto
    case senalInterrumpida(TipoLevantamiento)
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

struct ResultadoDelAnalisis {
    let validacion: ResultadoValidacion
    let segmento: SegmentoDeIntento
    let duracionDelVideo: TimeInterval
    var rango: ClosedRange<TimeInterval>? = nil
    var velocidad: VelocidadDelLevantamiento? = nil
}

struct AnalizarVideoService {
    let context: NSManagedObjectContext
    let videoService: VideoService
    let extractor: any ExtractorDePoses
    let almacenDePoses: AlmacenDePoses

    let seguidor: any SeguidorDeBanca
    let almacenDeBanca: AlmacenDeBanca
    let almacenDeDisco: AlmacenDeBanca

    static let fpsDelSeguimiento: Double = 60

    static let cuadrosMinimosConPersona = 5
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

        let extraccion = try await extractor.extraer(de: archivo, fpsMaximo: fpsMaximo, rango: rango)
        try? almacenDePoses.guardar(extraccion, rango: rango, para: video.id)
        almacenDeBanca.eliminar(para: video.id)
        almacenDeDisco.eliminar(para: video.id)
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
        let velocidad = await seguirElDisco(disco, tipo: tipo, evaluacion: evaluacion, archivo: archivo, video: video, rango: rango)
        return try guardar(evaluacion.validacion, segmento: evaluacion.segmento, video: video, tipo: tipo, rango: rango, velocidad: velocidad)
    }

    @discardableResult
    func analizarBanca(
        _ video: Video,
        marcas: MarcasDeBanca,
        fpsMaximo: Double = AnalizarVideoService.fpsDelSeguimiento,
        rango: ClosedRange<TimeInterval>? = nil
    ) async throws -> ResultadoDelAnalisis {
        let archivo = try archivoExistente(de: video)
        let seguimiento = try await seguidor.seguir(en: archivo, marcas: marcas, hasta: rango?.upperBound, fpsMaximo: fpsMaximo)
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
