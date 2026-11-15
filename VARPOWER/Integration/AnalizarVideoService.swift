import CoreData
import Foundation

enum ErrorDeAnalisis: LocalizedError {
    case archivoNoEncontrado
    case personaNoDetectada
    case datosInsuficientes

    var errorDescription: String? {
        switch self {
        case .archivoNoEncontrado:
            return "No se encontró el archivo del video."
        case .personaNoDetectada:
            return "No se detectó a un atleta en el video. Probá con buena iluminación, de cuerpo entero y con la cámara de costado."
        case .datosInsuficientes:
            return "No se pudieron medir todas las articulaciones necesarias. Probá con un ángulo lateral donde se vea el cuerpo completo."
        }
    }
}

/// Caso de uso completo: video guardado → Vision → motor de reglas → Core Data.
struct AnalizarVideoService {
    let context: NSManagedObjectContext
    let videoService: VideoService
    let extractor: any ExtractorDePoses

    /// Mínimo de cuadros con persona para que el análisis tenga sentido.
    static let cuadrosMinimosConPersona = 5
    /// Mínima fracción de cuadros analizados donde tiene que aparecer el atleta.
    static let proporcionMinimaConPersona = 0.5

    init(context: NSManagedObjectContext, videoService: VideoService? = nil, extractor: (any ExtractorDePoses)? = nil) {
        self.context = context
        self.videoService = videoService ?? VideoService(context: context)
        self.extractor = extractor ?? ExtractorVision()
    }

    /// Analiza un video ya importado y guarda el resultado como `Intento`.
    /// Si el video ya estaba analizado, el análisis anterior se reemplaza.
    ///
    /// - Throws: `ErrorDeAnalisis` si el video no sirve para analizar (no se guarda nada en ese caso).
    @discardableResult
    func analizar(_ video: Video, tipo: TipoLevantamiento, fpsMaximo: Double = 30) async throws -> ResultadoValidacion {
        let archivo = videoService.urlDelArchivo(de: video)
        guard FileManager.default.fileExists(atPath: archivo.path) else {
            throw ErrorDeAnalisis.archivoNoEncontrado
        }

        let extraccion = try await extractor.extraer(de: archivo, fpsMaximo: fpsMaximo)
        guard extraccion.cuadrosConPersona >= Self.cuadrosMinimosConPersona,
              extraccion.proporcionConPersona >= Self.proporcionMinimaConPersona else {
            throw ErrorDeAnalisis.personaNoDetectada
        }

        let resultado = validar(tipo, secuencia: TraductorDePose.fotogramas(de: extraccion))
        // Si el motor no pudo medir alguna regla, el resultado no es confiable: no se guarda como
        // si el levantamiento fuera válido o inválido.
        guard !resultado.violaciones.contains(.datosInsuficientes) else {
            throw ErrorDeAnalisis.datosInsuficientes
        }

        do {
            if let previo = video.intento { context.delete(previo) }
            try AnalisisService(context: context).guardarAnalisis(resultado: resultado, video: video, tipo: tipo)
        } catch {
            context.rollback()
            throw error
        }
        return resultado
    }
}
