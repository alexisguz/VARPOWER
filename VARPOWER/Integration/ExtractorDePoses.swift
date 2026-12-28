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

nonisolated protocol ExtractorDePoses {
    func extraer(de url: URL, fpsMaximo: Double, rango: ClosedRange<TimeInterval>?) async throws -> ExtraccionDePoses
}

nonisolated protocol DetectorDePose {
    func detectar(en cuadro: CMSampleBuffer, orientacion: CGImagePropertyOrientation) throws -> [[VNHumanBodyPoseObservation.JointName: PuntoDetectado]]

    func elegirGiro(para url: URL, rango: ClosedRange<TimeInterval>?) async -> GiroAdicional
}

extension DetectorDePose {
    func elegirGiro(para url: URL, rango: ClosedRange<TimeInterval>?) async -> GiroAdicional { .ninguno }
}

nonisolated enum GiroAdicional: Equatable, CaseIterable {
    case ninguno
    case antihorario
    case horario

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

    func devolver(_ punto: CGPoint) -> CGPoint {
        switch self {
        case .ninguno: return punto
        case .antihorario: return CGPoint(x: punto.y, y: 1 - punto.x)
        case .horario: return CGPoint(x: 1 - punto.y, y: punto.x)
        }
    }

    static func elegir(puntajes: [GiroAdicional: Double], mejoraMinima: Double = 1.25) -> GiroAdicional {
        let sinGiro = puntajes[.ninguno] ?? 0
        guard let mejor = puntajes.filter({ $0.key != .ninguno }).max(by: { $0.value < $1.value }) else { return .ninguno }
        return mejor.value >= sinGiro * mejoraMinima && mejor.value - sinGiro >= 0.5 ? mejor.key : .ninguno
    }
}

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

    func elegirGiro(para url: URL, rango: ClosedRange<TimeInterval>?) async -> GiroAdicional {
        let asset = AVURLAsset(url: url)
        guard let duracion = try? await asset.load(.duration).seconds, duracion.isFinite, duracion > 0 else { return .ninguno }
        let desde = max(rango?.lowerBound ?? 0, 0)
        let hasta = min(rango?.upperBound ?? duracion, duracion)
        guard hasta > desde else { return .ninguno }

        let generador = AVAssetImageGenerator(asset: asset)
        generador.appliesPreferredTrackTransform = true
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

nonisolated struct ExtractorVision: ExtractorDePoses {
    let detector: any DetectorDePose

    init(detector: (any DetectorDePose)? = nil) {
        self.detector = detector ?? DetectorVision()
    }

    @concurrent
    func extraer(de url: URL, fpsMaximo: Double, rango: ClosedRange<TimeInterval>?) async throws -> ExtraccionDePoses {
        let asset = AVURLAsset(url: url)
        guard let pista = try await asset.loadTracks(withMediaType: .video).first else {
            throw ErrorDeExtraccion.sinPistaDeVideo
        }
        let orientacionDelVideo = Self.orientacion(de: try await pista.load(.preferredTransform))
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

    static func articulaciones(de observacion: VNHumanBodyPoseObservation) -> [VNHumanBodyPoseObservation.JointName: PuntoDetectado] {
        var resultado: [VNHumanBodyPoseObservation.JointName: PuntoDetectado] = [:]
        for (nombreVision, _) in TraductorDePose.correspondencias {
            guard let punto = try? observacion.recognizedPoint(nombreVision), punto.confidence > 0 else { continue }
            resultado[nombreVision] = PuntoDetectado(ubicacion: punto.location, confianza: punto.confidence)
        }
        return resultado
    }

    static func elegirAtleta(
        entre candidatos: [[VNHumanBodyPoseObservation.JointName: PuntoDetectado]]
    ) -> [VNHumanBodyPoseObservation.JointName: PuntoDetectado]? {
        func puntaje(_ persona: [VNHumanBodyPoseObservation.JointName: PuntoDetectado]) -> Float {
            persona.values.reduce(0) { $0 + $1.confianza }
        }
        guard let mejor = candidatos.max(by: { puntaje($0) < puntaje($1) }), puntaje(mejor) > 0 else { return nil }
        return mejor
    }

    static func orientacion(de transformacion: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (Int(transformacion.a.rounded()), Int(transformacion.b.rounded()),
                Int(transformacion.c.rounded()), Int(transformacion.d.rounded())) {
        case (0, 1, -1, 0): return .right
        case (0, -1, 1, 0): return .left
        case (-1, 0, 0, -1): return .down
        default: return .up
        }
    }
}
