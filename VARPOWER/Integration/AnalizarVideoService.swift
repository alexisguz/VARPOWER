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
            return "El video termina antes de que completes el levantamiento. Elegí un video que incluya hasta que terminás de subir."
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
}

/// Caso de uso completo: video guardado → Vision → motor de reglas → Core Data.
struct AnalizarVideoService {
    let context: NSManagedObjectContext
    let videoService: VideoService
    let extractor: any ExtractorDePoses
    /// Dónde se guardan las posiciones detectadas, para la pantalla de análisis visual.
    let almacenDePoses: AlmacenDePoses

    /// Mínimo de cuadros con persona para que el análisis tenga sentido.
    static let cuadrosMinimosConPersona = 5
    /// Mínima fracción de cuadros analizados donde tiene que aparecer el atleta.
    static let proporcionMinimaConPersona = 0.5

    init(context: NSManagedObjectContext, videoService: VideoService? = nil, extractor: (any ExtractorDePoses)? = nil) {
        self.context = context
        self.videoService = videoService ?? VideoService(context: context)
        self.extractor = extractor ?? ExtractorVision()
        self.almacenDePoses = AlmacenDePoses(directorio: self.videoService.directorio)
    }

    /// Analiza un video ya importado y guarda el resultado como `Intento`.
    /// Si el video ya estaba analizado, el análisis anterior se reemplaza.
    ///
    /// El video NO necesita estar recortado: se detecta solo dónde empieza y termina el levantamiento
    /// (`segmentar`), y las reglas se aplican únicamente a ese tramo.
    ///
    /// - Parameter rango: Segundos del video donde buscar el levantamiento (por ejemplo, el recorte manual
    ///   del atleta). Si es nil se busca en todo el video.
    /// - Throws: `ErrorDeAnalisis` si el video no sirve para analizar (no se guarda nada en ese caso).
    @discardableResult
    func analizar(
        _ video: Video,
        tipo: TipoLevantamiento,
        fpsMaximo: Double = 30,
        rango: ClosedRange<TimeInterval>? = nil
    ) async throws -> ResultadoDelAnalisis {
        let archivo = videoService.urlDelArchivo(de: video)
        guard FileManager.default.fileExists(atPath: archivo.path) else {
            throw ErrorDeAnalisis.archivoNoEncontrado
        }

        // El extractor analiza solo el rango pedido, así que "¿apareció el atleta?" se mide dentro de lo
        // que el atleta eligió y no sobre partes del video que ya descartó (acomodar la cámara, etc.).
        let extraccion = try await extractor.extraer(de: archivo, fpsMaximo: fpsMaximo, rango: rango)
        // Se guardan siempre, incluso si el análisis se rechaza más abajo: sirven justamente para ver POR QUÉ
        // no se pudo analizar. Si no se pueden guardar, el análisis sigue igual.
        try? almacenDePoses.guardar(extraccion, rango: rango, para: video.id)
        guard extraccion.cuadrosConPersona >= Self.cuadrosMinimosConPersona,
              extraccion.proporcionConPersona >= Self.proporcionMinimaConPersona else {
            throw ErrorDeAnalisis.personaNoDetectada
        }

        let fotogramas = TraductorDePose.fotogramas(de: extraccion)
        let segmento: SegmentoDeIntento
        switch segmentar(tipo, secuencia: fotogramas, rango: rango) {
        case .success(let encontrado): segmento = encontrado
        case .failure(.datosInsuficientes): throw ErrorDeAnalisis.datosInsuficientes
        case .failure(.recorridoInsuficiente): throw ErrorDeAnalisis.movimientoNoDetectado(tipo)
        case .failure(.ascensoIncompleto): throw ErrorDeAnalisis.ascensoIncompleto
        }

        // Si durante el levantamiento hay un hueco largo sin medir el punto que se sigue, cualquier regla que mida
        // sobre esos cuadros estaría hablando de datos inventados: es mejor no dar veredicto.
        guard segmento.huecoMaximoDeLaSenal <= ParametrosDeSegmentacion.porDefecto.huecoMaximoAceptable else {
            throw ErrorDeAnalisis.senalInterrumpida(tipo)
        }

        let resultado = validar(tipo, secuencia: recortar(fotogramas, a: segmento))
        // Si el motor no pudo medir alguna regla, el resultado no es confiable: no se guarda como
        // si el levantamiento fuera válido o inválido.
        guard !resultado.violaciones.contains(.datosInsuficientes) else {
            throw ErrorDeAnalisis.datosInsuficientes
        }

        do {
            if let previo = video.intento { context.delete(previo) }
            try AnalisisService(context: context).guardarAnalisis(
                resultado: resultado,
                video: video,
                tipo: tipo,
                inicioSegundos: segmento.inicio,
                finSegundos: segmento.fin
            )
        } catch {
            context.rollback()
            throw error
        }
        return ResultadoDelAnalisis(validacion: resultado, segmento: segmento, duracionDelVideo: video.duracionSegundos)
    }
}
