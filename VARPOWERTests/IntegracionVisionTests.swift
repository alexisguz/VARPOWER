import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import Testing
import Vision
@testable import VARPOWER

/// Partes de la integración con Vision que no necesitan una persona real: muestreo, traducción
/// de articulaciones, elección del atleta y orientación del video.
@Suite("Integración con Vision")
struct IntegracionVisionTests {

    private func punto(_ x: Double, _ y: Double, _ confianza: Float = 0.9) -> PuntoDetectado {
        PuntoDetectado(ubicacion: CGPoint(x: x, y: y), confianza: confianza)
    }

    // MARK: - Muestreo

    @Test("Con 60 fps de origen y tope de 30 se analiza un cuadro de cada dos")
    func muestreaA30DeUnVideoDe60() {
        var muestreo = MuestreoDeFotogramas(fpsMaximo: 30)
        let timestamps = (0..<60).map { Double($0) / 60 }

        let procesados = timestamps.filter { muestreo.debeProcesar(timestamp: $0) }

        #expect(procesados.count == 30)
        #expect(procesados.first == 0)
    }

    @Test("Con 30 fps de origen y tope de 30 se analizan todos los cuadros")
    func noDescartaSiYaEstaEnElTope() {
        var muestreo = MuestreoDeFotogramas(fpsMaximo: 30)
        let timestamps = (0..<30).map { Double($0) / 30 }

        #expect(timestamps.filter { muestreo.debeProcesar(timestamp: $0) }.count == 30)
    }

    @Test("El tope de cuadros por segundo reduce la cantidad analizada")
    func topeBajo() {
        var muestreo = MuestreoDeFotogramas(fpsMaximo: 10)
        let timestamps = (0..<60).map { Double($0) / 30 }   // 2 s a 30 fps

        let procesados = timestamps.filter { muestreo.debeProcesar(timestamp: $0) }

        #expect(procesados.count == 20)
    }

    @Test("Sin tope (0) se analizan todos los cuadros")
    func sinTope() {
        var muestreo = MuestreoDeFotogramas(fpsMaximo: 0)

        #expect((0..<10).allSatisfy { muestreo.debeProcesar(timestamp: Double($0) * 0.001) })
    }

    // MARK: - Traducción a Fotograma

    @Test("Las 12 articulaciones se traducen respetando izquierda y derecha")
    func traduceLasDoceArticulaciones() throws {
        var articulaciones: [VNHumanBodyPoseObservation.JointName: PuntoDetectado] = [:]
        for (indice, par) in TraductorDePose.correspondencias.enumerated() {
            articulaciones[par.vision] = punto(Double(indice) / 20, 0.5)
        }
        let muestra = MuestraDePose(timestamp: 1.5, articulaciones: articulaciones)

        let fotograma = try #require(TraductorDePose.fotograma(de: muestra))

        #expect(fotograma.timestamp == 1.5)
        #expect(fotograma.puntos.count == 12)
        #expect(Set(fotograma.puntos.keys) == Set(NombreArticulacion.allCases))
        // Un punto concreto de cada lado: la cadera izquierda de Vision es la cadera izquierda del motor.
        #expect(fotograma.puntos[.caderaIzquierda] == articulaciones[.leftHip]?.ubicacion)
        #expect(fotograma.puntos[.caderaDerecha] == articulaciones[.rightHip]?.ubicacion)
        #expect(fotograma.puntos[.muñecaIzquierda] == articulaciones[.leftWrist]?.ubicacion)
        #expect(fotograma.puntos[.tobilloDerecho] == articulaciones[.rightAnkle]?.ubicacion)
        #expect(fotograma.confianzas[.rodillaIzquierda] != nil)
    }

    @Test("Los puntos con confianza baja se descartan")
    func descartaConfianzaBaja() throws {
        let muestra = MuestraDePose(timestamp: 0, articulaciones: [
            .leftHip: punto(0.4, 0.5, 0.9),
            .rightHip: punto(0.6, 0.5, 0.1),   // Vision "no la vio bien"
            .leftKnee: punto(0.4, 0.3, 0.3)    // justo en el mínimo: se conserva
        ])

        let fotograma = try #require(TraductorDePose.fotograma(de: muestra, confianzaMinima: 0.3))

        #expect(fotograma.puntos[.caderaIzquierda] != nil)
        #expect(fotograma.puntos[.caderaDerecha] == nil)
        #expect(fotograma.puntos[.rodillaIzquierda] != nil)
    }

    @Test("Una muestra sin articulaciones útiles no genera Fotograma")
    func muestraVacia() {
        let sinNada = MuestraDePose(timestamp: 0, articulaciones: [:])
        let soloBajaConfianza = MuestraDePose(timestamp: 0, articulaciones: [.leftHip: punto(0.5, 0.5, 0.05)])

        #expect(TraductorDePose.fotograma(de: sinNada) == nil)
        #expect(TraductorDePose.fotograma(de: soloBajaConfianza) == nil)
    }

    @Test("La secuencia para el motor sale ordenada por tiempo y sin cuadros vacíos")
    func secuenciaOrdenada() {
        let extraccion = ExtraccionDePoses(muestras: [
            MuestraDePose(timestamp: 0.4, articulaciones: [.leftHip: punto(0.5, 0.5)]),
            MuestraDePose(timestamp: 0.0, articulaciones: [.leftHip: punto(0.5, 0.6)]),
            MuestraDePose(timestamp: 0.2, articulaciones: [:])
        ], cuadrosAnalizados: 3)

        let fotogramas = TraductorDePose.fotogramas(de: extraccion)

        #expect(fotogramas.map(\.timestamp) == [0.0, 0.4])
    }

    @Test("La proporción de cuadros con persona se calcula sobre los analizados")
    func proporcion() {
        let muestra = MuestraDePose(timestamp: 0, articulaciones: [.leftHip: punto(0.5, 0.5)])

        #expect(ExtraccionDePoses(muestras: [muestra, muestra], cuadrosAnalizados: 8).proporcionConPersona == 0.25)
        #expect(ExtraccionDePoses(muestras: [], cuadrosAnalizados: 0).proporcionConPersona == 0)
    }

    // MARK: - Elegir al atleta

    @Test("Con varias personas se elige a la de mayor confianza total")
    func eligeAlAtletaPrincipal() {
        let fondo: [VNHumanBodyPoseObservation.JointName: PuntoDetectado] = [
            .leftHip: punto(0.1, 0.5, 0.4), .rightHip: punto(0.2, 0.5, 0.4)
        ]
        let primerPlano: [VNHumanBodyPoseObservation.JointName: PuntoDetectado] = [
            .leftHip: punto(0.5, 0.5, 0.9), .rightHip: punto(0.6, 0.5, 0.9), .leftKnee: punto(0.5, 0.3, 0.9)
        ]

        let elegida = ExtractorVision.elegirAtleta(entre: [fondo, primerPlano])

        #expect(elegida == primerPlano)
    }

    @Test("Sin candidatos o sin confianza no hay atleta")
    func sinAtleta() {
        #expect(ExtractorVision.elegirAtleta(entre: []) == nil)
        #expect(ExtractorVision.elegirAtleta(entre: [[.leftHip: punto(0, 0, 0)]]) == nil)
    }

    // MARK: - Orientación

    @Test("La transformación de la pista se traduce a la orientación de la imagen")
    func orientaciones() {
        #expect(ExtractorVision.orientacion(de: CGAffineTransform(a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0)) == .up)
        #expect(ExtractorVision.orientacion(de: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 0, ty: 0)) == .right)
        #expect(ExtractorVision.orientacion(de: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 0)) == .left)
        #expect(ExtractorVision.orientacion(de: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 0, ty: 0)) == .down)
    }
}

/// Detector falso: devuelve siempre la misma persona (o ninguna), sin usar Vision.
nonisolated struct DetectorFijo: DetectorDePose {
    let personas: [[VNHumanBodyPoseObservation.JointName: PuntoDetectado]]
    func detectar(en cuadro: CMSampleBuffer, orientacion: CGImagePropertyOrientation) throws -> [[VNHumanBodyPoseObservation.JointName: PuntoDetectado]] {
        personas
    }
}

nonisolated struct DetectorQueFalla: DetectorDePose {
    func detectar(en cuadro: CMSampleBuffer, orientacion: CGImagePropertyOrientation) throws -> [[VNHumanBodyPoseObservation.JointName: PuntoDetectado]] {
        throw ErrorDeExtraccion.visionNoDisponible("falla simulada")
    }
}

/// Lectura real de videos con AVFoundation. La detección se reemplaza por un detector falso,
/// porque Vision no funciona en el simulador de iOS (ver `DetectorVision`).
@MainActor
@Suite("Extractor de poses con video real", .serialized)
struct ExtractorVisionTests {

    private let atleta: [VNHumanBodyPoseObservation.JointName: PuntoDetectado] = [
        .leftHip: PuntoDetectado(ubicacion: CGPoint(x: 0.4, y: 0.5), confianza: 0.9),
        .rightHip: PuntoDetectado(ubicacion: CGPoint(x: 0.6, y: 0.5), confianza: 0.9)
    ]

    private func carpetaTemporal() throws -> URL {
        let carpeta = FileManager.default.temporaryDirectory.appending(path: "ExtractorTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        return carpeta
    }

    @Test("Se leen todos los cuadros del video con sus tiempos")
    func leeTodosLosCuadros() async throws {
        let carpeta = try carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let video = try await VideosDePrueba.crear(en: carpeta, segundos: 1, fps: 10)

        let extraccion = try await ExtractorVision(detector: DetectorFijo(personas: [atleta])).extraer(de: video, fpsMaximo: 30, rango: nil)

        #expect(extraccion.cuadrosAnalizados == 10)
        #expect(extraccion.cuadrosConPersona == 10)
        #expect(extraccion.proporcionConPersona == 1)
        let tiempos = extraccion.muestras.map(\.timestamp)
        #expect(tiempos.first == 0)
        #expect(tiempos == tiempos.sorted())
        #expect(abs((tiempos.last ?? 0) - 0.9) < 0.01)   // 10 cuadros a 10 fps: el último en 0.9 s
    }

    @Test("El tope de cuadros por segundo se respeta al leer el video")
    func respetaElTope() async throws {
        let carpeta = try carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let video = try await VideosDePrueba.crear(en: carpeta, segundos: 2, fps: 10)

        let extraccion = try await ExtractorVision(detector: DetectorFijo(personas: [atleta])).extraer(de: video, fpsMaximo: 5, rango: nil)

        #expect(extraccion.cuadrosAnalizados == 10)   // 2 s * 5 fps
    }

    @Test("Con un rango solo se analiza ese tramo, con los tiempos relativos al video completo")
    func conRango() async throws {
        let carpeta = try carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let video = try await VideosDePrueba.crear(en: carpeta, segundos: 3, fps: 10)   // cuadros en 0.0, 0.1 ... 2.9 s

        let extraccion = try await ExtractorVision(detector: DetectorFijo(personas: [atleta])).extraer(de: video, fpsMaximo: 30, rango: 1.0...2.0)

        #expect(extraccion.cuadrosAnalizados == 11)   // 1.0, 1.1 ... 2.0
        let tiempos = extraccion.muestras.map(\.timestamp)
        #expect(tiempos.allSatisfy { $0 >= 1.0 - 0.01 && $0 <= 2.0 + 0.01 }, "tiempos = \(tiempos)")
        #expect(abs((tiempos.first ?? 0) - 1.0) < 0.01)
    }

    @Test("Un video donde no se detecta a nadie da cero muestras")
    func sinPersonas() async throws {
        let carpeta = try carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let video = try await VideosDePrueba.crear(en: carpeta, segundos: 1, fps: 10)

        let extraccion = try await ExtractorVision(detector: DetectorFijo(personas: [])).extraer(de: video, fpsMaximo: 30, rango: nil)

        #expect(extraccion.cuadrosAnalizados == 10)
        #expect(extraccion.cuadrosConPersona == 0)
        #expect(extraccion.proporcionConPersona == 0)
    }

    @Test("Si el detector falla, el error se propaga")
    func detectorQueFalla() async throws {
        let carpeta = try carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let video = try await VideosDePrueba.crear(en: carpeta, segundos: 1, fps: 10)

        await #expect(throws: ErrorDeExtraccion.self) {
            try await ExtractorVision(detector: DetectorQueFalla()).extraer(de: video, fpsMaximo: 30, rango: nil)
        }
    }

    @Test("Un archivo que no es video da error y no se cuelga")
    func archivoInvalido() async throws {
        let archivo = FileManager.default.temporaryDirectory.appending(path: "no-es-video-\(UUID().uuidString).mov")
        try Data("texto".utf8).write(to: archivo)
        defer { try? FileManager.default.removeItem(at: archivo) }

        await #expect(throws: (any Error).self) {
            try await ExtractorVision(detector: DetectorFijo(personas: [atleta])).extraer(de: archivo, fpsMaximo: 30, rango: nil)
        }
    }

    @Test("Vision real: en el simulador falla con un error claro; en un iPhone no detecta a nadie en un video sin personas")
    func visionReal() async throws {
        let carpeta = try carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let video = try await VideosDePrueba.crear(en: carpeta, segundos: 1, fps: 10)

        #if targetEnvironment(simulator)
        await #expect(throws: ErrorDeExtraccion.self) {
            try await ExtractorVision().extraer(de: video, fpsMaximo: 30, rango: nil)
        }
        #else
        let extraccion = try await ExtractorVision().extraer(de: video, fpsMaximo: 30, rango: nil)
        #expect(extraccion.cuadrosAnalizados == 10)
        #expect(extraccion.cuadrosConPersona == 0)
        #endif
    }
}
