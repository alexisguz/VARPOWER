import AVFoundation
import CoreGraphics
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

    /// Decide si conviene girar la imagen antes de pasarla por Vision (ver `GiroAdicional`).
    func elegirGiro(para url: URL, rango: ClosedRange<TimeInterval>?) async -> GiroAdicional
}

extension DetectorDePose {
    /// Por defecto no se gira nada (los detectores falsos de los tests no lo necesitan).
    func elegirGiro(para url: URL, rango: ClosedRange<TimeInterval>?) async -> GiroAdicional { .ninguno }
}

/// Giro de 90° que se le aplica a la imagen ANTES de pasarla por Vision.
///
/// Vision se entrena sobre todo con personas de pie. Un atleta acostado en el banco queda casi sin detectar
/// (confianza ~0.15 en hombros y caderas); girando la imagen 90° para que quede "parado" la confianza sube a ~0.6.
/// Las posiciones que devuelve Vision están en la imagen girada, así que `devolver` las lleva de vuelta al
/// encuadre original: para el resto de la app el video nunca se giró.
nonisolated enum GiroAdicional: Equatable, CaseIterable {
    case ninguno
    /// Gira la imagen 90° en sentido antihorario (un atleta acostado con la cabeza a la derecha queda de pie).
    case antihorario
    /// Gira la imagen 90° en sentido horario (cabeza a la izquierda).
    case horario

    /// Orientación final para Vision: la del video (`base`) más este giro.
    func orientacion(sobre base: CGImagePropertyOrientation) -> CGImagePropertyOrientation {
        let cuartosBase: Int
        switch base {
        case .right: cuartosBase = 1
        case .down: cuartosBase = 2
        case .left: cuartosBase = 3
        default: cuartosBase = 0
        }
        let giro: Int
        switch self {
        case .ninguno: giro = 0
        case .antihorario: giro = 3
        case .horario: giro = 1
        }
        switch (cuartosBase + giro) % 4 {
        case 1: return .right
        case 2: return .down
        case 3: return .left
        default: return .up
        }
    }

    /// Pasa un punto normalizado de Vision (origen abajo a la izquierda) de la imagen girada a la original.
    func devolver(_ punto: CGPoint) -> CGPoint {
        switch self {
        case .ninguno: return punto
        case .antihorario: return CGPoint(x: punto.y, y: 1 - punto.x)
        case .horario: return CGPoint(x: 1 - punto.y, y: punto.x)
        }
    }

    /// Elige el giro a partir del puntaje medio de cada uno (suma de confianzas de hombros, codos, muñecas y
    /// caderas). Solo se gira si mejora claramente: sin giro es lo normal y no hay por qué arriesgarse.
    static func elegir(puntajes: [GiroAdicional: Double], mejoraMinima: Double = 1.25) -> GiroAdicional {
        let sinGiro = puntajes[.ninguno] ?? 0
        guard let mejor = puntajes.filter({ $0.key != .ninguno }).max(by: { $0.value < $1.value }) else { return .ninguno }
        return mejor.value >= sinGiro * mejoraMinima && mejor.value - sinGiro >= 0.5 ? mejor.key : .ninguno
    }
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

    /// Prueba unos cuadros repartidos por el video con cada giro y se queda con el que mejor ve el torso.
    func elegirGiro(para url: URL, rango: ClosedRange<TimeInterval>?) async -> GiroAdicional {
        let asset = AVURLAsset(url: url)
        guard let duracion = try? await asset.load(.duration).seconds, duracion.isFinite, duracion > 0 else { return .ninguno }
        let desde = max(rango?.lowerBound ?? 0, 0)
        let hasta = min(rango?.upperBound ?? duracion, duracion)
        guard hasta > desde else { return .ninguno }

        let generador = AVAssetImageGenerator(asset: asset)
        generador.appliesPreferredTrackTransform = true   // imágenes ya derechas, tal como se ven
        // Sin esto el generador devuelve el cuadro clave más cercano (puede haber uno cada varios segundos) y los
        // cuadros de prueba se repetirían.
        generador.requestedTimeToleranceBefore = .zero
        generador.requestedTimeToleranceAfter = .zero
        generador.maximumSize = CGSize(width: 1280, height: 1280)
        let tiempos = (1...8).map { desde + (hasta - desde) * Double($0) / 9 }

        let torso: [VNHumanBodyPoseObservation.JointName] = [.leftShoulder, .rightShoulder, .leftElbow, .rightElbow, .leftWrist, .rightWrist, .leftHip, .rightHip]
        var suma: [GiroAdicional: Double] = [:]
        var cuadros = 0
        for tiempo in tiempos {
            guard let imagen = try? generador.copyCGImage(at: CMTime(seconds: tiempo, preferredTimescale: 600), actualTime: nil) else { continue }
            cuadros += 1
            for giro in GiroAdicional.allCases {
                let solicitud = VNDetectHumanBodyPoseRequest()
                guard (try? VNImageRequestHandler(cgImage: imagen, orientation: giro.orientacion(sobre: .up)).perform([solicitud])) != nil else { continue }
                let mejor = (solicitud.results ?? []).map { persona in
                    torso.reduce(0.0) { $0 + Double((try? persona.recognizedPoint($1).confidence) ?? 0) }
                }.max() ?? 0
                suma[giro, default: 0] += mejor
            }
        }
        guard cuadros > 0 else { return .ninguno }
        return GiroAdicional.elegir(puntajes: suma.mapValues { $0 / Double(cuadros) })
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
        let orientacionDelVideo = Self.orientacion(de: try await pista.load(.preferredTransform))
        // Si el atleta está acostado (press de banca), se gira la imagen para que Vision lo vea "parado".
        let giro = await detector.elegirGiro(para: url, rango: rango)
        let orientacion = giro.orientacion(sobre: orientacionDelVideo)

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

            let candidatos = try detector.detectar(en: cuadro, orientacion: orientacion).map { persona in
                persona.mapValues { PuntoDetectado(ubicacion: giro.devolver($0.ubicacion), confianza: $0.confianza) }
            }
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
