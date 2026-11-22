import AVFoundation
import Foundation
import ImageIO
import Vision

enum ErrorDeExtraccion: LocalizedError {
    case sinPistaDeVideo
    case noSePudoLeer
    case visionNoDisponible(String)

    var errorDescription: String? {
        switch self {
        case .sinPistaDeVideo:
            return "El archivo no tiene una pista de video."
        case .noSePudoLeer:
            return "No se pudo leer el video."
        case .visionNoDisponible(let detalle):
            #if targetEnvironment(simulator)
            return "La detección de pose de Vision no funciona en el simulador de iOS. Probá en un iPhone real. (\(detalle))"
            #else
            return "No se pudo ejecutar la detección de pose: \(detalle)"
            #endif
        }
    }
}

/// Recorre un video y devuelve las articulaciones detectadas en cada cuadro.
/// Es un protocolo para poder reemplazarlo en los tests (no hay personas en los videos de prueba).
nonisolated protocol ExtractorDePoses {
    /// - Parameter rango: Segundos del video que se analizan (el recorte manual del atleta); nil = todo el video.
    ///   Los timestamps de las muestras siempre son relativos al inicio del video completo.
    func extraer(de url: URL, fpsMaximo: Double, rango: ClosedRange<TimeInterval>?) async throws -> ExtraccionDePoses
}

/// Detecta personas en un cuadro. Separado del lector de video para poder probar la lectura
/// (cuadros, tiempos, muestreo) sin Vision, que no funciona en el simulador de iOS.
nonisolated protocol DetectorDePose {
    /// Una entrada por persona detectada, con sus articulaciones.
    func detectar(en cuadro: CMSampleBuffer, orientacion: CGImagePropertyOrientation) throws -> [[VNHumanBodyPoseObservation.JointName: PuntoDetectado]]
}

/// Detector real: `VNDetectHumanBodyPoseRequest`. Solo funciona en un dispositivo físico: en el
/// simulador Vision responde "Unable to setup request in VNDetectHumanBodyPoseRequest".
nonisolated struct DetectorVision: DetectorDePose {
    func detectar(en cuadro: CMSampleBuffer, orientacion: CGImagePropertyOrientation) throws -> [[VNHumanBodyPoseObservation.JointName: PuntoDetectado]] {
        let solicitud = VNDetectHumanBodyPoseRequest()
        do {
            try VNImageRequestHandler(cmSampleBuffer: cuadro, orientation: orientacion).perform([solicitud])
        } catch {
            throw ErrorDeExtraccion.visionNoDisponible(error.localizedDescription)
        }
        return (solicitud.results ?? []).map(ExtractorVision.articulaciones(de:))
    }
}

/// Implementación real con AVFoundation (lectura cuadro a cuadro) y Vision (`VNDetectHumanBodyPoseRequest`).
/// Todo corre on-device, sin red.
nonisolated struct ExtractorVision: ExtractorDePoses {
    let detector: any DetectorDePose

    init(detector: (any DetectorDePose)? = nil) {
        self.detector = detector ?? DetectorVision()
    }

    /// `@concurrent`: la lectura y la detección son pesadas y no deben correr en el hilo principal.
    @concurrent
    func extraer(de url: URL, fpsMaximo: Double, rango: ClosedRange<TimeInterval>?) async throws -> ExtraccionDePoses {
        let asset = AVURLAsset(url: url)
        guard let pista = try await asset.loadTracks(withMediaType: .video).first else {
            throw ErrorDeExtraccion.sinPistaDeVideo
        }
        // Los videos de iPhone grabados en vertical se guardan "acostados" con una transformación.
        // Hay que decirle a Vision cómo está girada la imagen para que detecte al atleta parado.
        let orientacion = Self.orientacion(de: try await pista.load(.preferredTransform))

        let lector = try AVAssetReader(asset: asset)
        let salida = AVAssetReaderTrackOutput(
            track: pista,
            outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        )
        salida.alwaysCopiesSampleData = false
        guard lector.canAdd(salida) else { throw ErrorDeExtraccion.noSePudoLeer }
        lector.add(salida)
        guard lector.startReading() else { throw ErrorDeExtraccion.noSePudoLeer }

        var muestreo = MuestreoDeFotogramas(fpsMaximo: fpsMaximo)
        var inicio: TimeInterval?
        var muestras: [MuestraDePose] = []
        var analizados = 0

        while let cuadro = salida.copyNextSampleBuffer() {
            try Task.checkCancellation()

            let instante = CMSampleBufferGetPresentationTimeStamp(cuadro).seconds
            let origen = inicio ?? instante
            inicio = origen
            let timestamp = instante - origen
            // Fuera del rango pedido no se gasta Vision: antes del inicio se salta, después del fin se termina.
            if let rango {
                if timestamp < rango.lowerBound { continue }
                if timestamp > rango.upperBound { break }
            }
            guard muestreo.debeProcesar(timestamp: timestamp) else { continue }
            analizados += 1

            let candidatos = try detector.detectar(en: cuadro, orientacion: orientacion)
            if let atleta = Self.elegirAtleta(entre: candidatos) {
                muestras.append(MuestraDePose(timestamp: timestamp, articulaciones: atleta))
            }
        }

        if lector.status == .failed { throw ErrorDeExtraccion.noSePudoLeer }
        return ExtraccionDePoses(muestras: muestras, cuadrosAnalizados: analizados)
    }

    // MARK: - Partes puras (testeables sin Vision ni video)

    /// Puntos de interés de una observación de Vision (solo las 12 articulaciones que usa el motor).
    static func articulaciones(de observacion: VNHumanBodyPoseObservation) -> [VNHumanBodyPoseObservation.JointName: PuntoDetectado] {
        var resultado: [VNHumanBodyPoseObservation.JointName: PuntoDetectado] = [:]
        for (nombreVision, _) in TraductorDePose.correspondencias {
            guard let punto = try? observacion.recognizedPoint(nombreVision), punto.confidence > 0 else { continue }
            resultado[nombreVision] = PuntoDetectado(ubicacion: punto.location, confianza: punto.confidence)
        }
        return resultado
    }

    /// Si Vision detecta a varias personas (público, otro atleta al fondo), se toma a la más
    /// "completa": la de mayor suma de confianzas. Se asume que el atleta es quien está en primer plano.
    static func elegirAtleta(
        entre candidatos: [[VNHumanBodyPoseObservation.JointName: PuntoDetectado]]
    ) -> [VNHumanBodyPoseObservation.JointName: PuntoDetectado]? {
        func puntaje(_ persona: [VNHumanBodyPoseObservation.JointName: PuntoDetectado]) -> Float {
            persona.values.reduce(0) { $0 + $1.confianza }
        }
        guard let mejor = candidatos.max(by: { puntaje($0) < puntaje($1) }), puntaje(mejor) > 0 else { return nil }
        return mejor
    }

    /// Orientación de la imagen según la transformación de la pista de video.
    static func orientacion(de transformacion: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (Int(transformacion.a.rounded()), Int(transformacion.b.rounded()),
                Int(transformacion.c.rounded()), Int(transformacion.d.rounded())) {
        case (0, 1, -1, 0): return .right   // vertical, el caso normal de un iPhone
        case (0, -1, 1, 0): return .left
        case (-1, 0, 0, -1): return .down
        default: return .up
        }
    }
}
