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

// MARK: - Giro de la imagen para atletas acostados

@Suite("Giro adicional de la imagen")
struct GiroAdicionalTests {

    @Test("La orientación final suma el giro a la orientación del video")
    func orientaciones() {
        // Video sin girar (.up)
        #expect(GiroAdicional.ninguno.orientacion(sobre: .up) == .up)
        #expect(GiroAdicional.antihorario.orientacion(sobre: .up) == .left)
        #expect(GiroAdicional.horario.orientacion(sobre: .up) == .right)
        // Video vertical de iPhone (.right): girar en sentido antihorario lo deja derecho de nuevo.
        #expect(GiroAdicional.ninguno.orientacion(sobre: .right) == .right)
        #expect(GiroAdicional.antihorario.orientacion(sobre: .right) == .up)
        #expect(GiroAdicional.horario.orientacion(sobre: .right) == .down)
        // Los otros dos casos
        #expect(GiroAdicional.antihorario.orientacion(sobre: .down) == .right)
        #expect(GiroAdicional.horario.orientacion(sobre: .down) == .left)
        #expect(GiroAdicional.antihorario.orientacion(sobre: .left) == .down)
        #expect(GiroAdicional.horario.orientacion(sobre: .left) == .up)
    }

    /// Lo que hace Vision al girar la imagen: lleva un punto del encuadre original al girado.
    private func girar(_ punto: CGPoint, _ giro: GiroAdicional) -> CGPoint {
        switch giro {
        case .ninguno: return punto
        case .antihorario: return CGPoint(x: 1 - punto.y, y: punto.x)   // 90° antihorarios
        case .horario: return CGPoint(x: punto.y, y: 1 - punto.x)       // 90° horarios
        }
    }

    @Test("Devolver un punto al encuadre original deshace el giro")
    func devolverDeshaceElGiro() {
        let puntos = [CGPoint(x: 0.1, y: 0.2), CGPoint(x: 0.9, y: 0.4), CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 0)]
        for giro in GiroAdicional.allCases {
            for punto in puntos {
                let vuelta = giro.devolver(girar(punto, giro))
                #expect(abs(vuelta.x - punto.x) < 1e-9 && abs(vuelta.y - punto.y) < 1e-9, "\(giro) \(punto) -> \(vuelta)")
            }
        }
    }

    @Test("Un atleta acostado con la cabeza a la derecha queda parado al girarlo en sentido antihorario")
    func atletaAcostado() {
        // Cabeza a la derecha del encuadre original (x alto) y los pies a la izquierda (x bajo), a media altura.
        let cabeza = CGPoint(x: 0.9, y: 0.4)
        let pies = CGPoint(x: 0.1, y: 0.4)

        let cabezaGirada = girar(cabeza, .antihorario)
        let piesGirados = girar(pies, .antihorario)

        // Girada, la cabeza queda ARRIBA de los pies (Vision: Y hacia arriba).
        #expect(cabezaGirada.y > piesGirados.y)
        // Y lo que informa Vision en esa imagen se devuelve a su lugar original.
        #expect(GiroAdicional.antihorario.devolver(cabezaGirada) == cabeza)
    }

    @Test("Solo se gira si mejora claramente la detección del torso")
    func decision() {
        // Sin giro ve bien: no se arriesga.
        #expect(GiroAdicional.elegir(puntajes: [.ninguno: 5.0, .antihorario: 5.5, .horario: 1.0]) == .ninguno)
        // Gira solo si mejora al menos 1.25 veces Y al menos 0.5 en el puntaje.
        #expect(GiroAdicional.elegir(puntajes: [.ninguno: 1.4, .antihorario: 2.6, .horario: 0.8]) == .antihorario)   // el caso del video de banca
        #expect(GiroAdicional.elegir(puntajes: [.ninguno: 1.4, .antihorario: 1.6, .horario: 0.8]) == .ninguno)       // mejora chica
        #expect(GiroAdicional.elegir(puntajes: [.ninguno: 0.1, .antihorario: 0.4, .horario: 0.0]) == .ninguno)       // mejora de 0.3: es ruido
        // Elige el mejor de los dos giros.
        #expect(GiroAdicional.elegir(puntajes: [.ninguno: 1.0, .antihorario: 2.0, .horario: 3.5]) == .horario)
        // Sin datos no se gira.
        #expect(GiroAdicional.elegir(puntajes: [:]) == .ninguno)
    }
}

/// Detector que "ve" a un atleta acostado SOLO si la imagen se gira: devuelve las posiciones en el encuadre girado,
/// como lo hace Vision, y anota con qué orientación se lo llamó.
nonisolated final class DetectorQueNecesitaGiro: DetectorDePose, @unchecked Sendable {
    private(set) var orientacionesRecibidas: [CGImagePropertyOrientation] = []
    let giroElegido: GiroAdicional
    /// Posiciones en el encuadre ORIGINAL (cabeza a la derecha).
    let cadera = CGPoint(x: 0.5, y: 0.4)
    let hombro = CGPoint(x: 0.8, y: 0.45)

    init(giroElegido: GiroAdicional) { self.giroElegido = giroElegido }

    func elegirGiro(para url: URL, rango: ClosedRange<TimeInterval>?) async -> GiroAdicional { giroElegido }

    func detectar(en cuadro: CMSampleBuffer, orientacion: CGImagePropertyOrientation) throws -> [[VNHumanBodyPoseObservation.JointName: PuntoDetectado]] {
        orientacionesRecibidas.append(orientacion)
        func girado(_ p: CGPoint) -> CGPoint {
            switch giroElegido {
            case .ninguno: return p
            case .antihorario: return CGPoint(x: 1 - p.y, y: p.x)
            case .horario: return CGPoint(x: p.y, y: 1 - p.x)
            }
        }
        return [[
            .leftHip: PuntoDetectado(ubicacion: girado(cadera), confianza: 0.9),
            .leftShoulder: PuntoDetectado(ubicacion: girado(hombro), confianza: 0.9)
        ]]
    }
}

@MainActor
@Suite("Extractor con giro", .serialized)
struct ExtractorConGiroTests {

    private func carpetaTemporal() throws -> URL {
        let carpeta = FileManager.default.temporaryDirectory.appending(path: "ExtractorGiroTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        return carpeta
    }

    @Test("Con giro, Vision recibe la imagen girada y las posiciones vuelven al encuadre original")
    func devuelveLasPosicionesAlEncuadreOriginal() async throws {
        let carpeta = try carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let video = try await VideosDePrueba.crear(en: carpeta, segundos: 1, fps: 10)
        let detector = DetectorQueNecesitaGiro(giroElegido: .antihorario)

        let extraccion = try await ExtractorVision(detector: detector).extraer(de: video, fpsMaximo: 30, rango: nil)

        // Vision recibió la orientación girada (el video de prueba no tiene rotación: .up -> .left).
        #expect(Set(detector.orientacionesRecibidas) == [.left])
        // Y la app ve las posiciones en el encuadre original, como si nunca se hubiera girado.
        let muestra = try #require(extraccion.muestras.first)
        let cadera = try #require(muestra.articulaciones[.leftHip]?.ubicacion)
        let hombro = try #require(muestra.articulaciones[.leftShoulder]?.ubicacion)
        #expect(abs(cadera.x - detector.cadera.x) < 1e-9 && abs(cadera.y - detector.cadera.y) < 1e-9)
        #expect(abs(hombro.x - detector.hombro.x) < 1e-9 && abs(hombro.y - detector.hombro.y) < 1e-9)
    }

    @Test("Sin giro todo queda como antes")
    func sinGiro() async throws {
        let carpeta = try carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let video = try await VideosDePrueba.crear(en: carpeta, segundos: 1, fps: 10)
        let detector = DetectorQueNecesitaGiro(giroElegido: .ninguno)

        let extraccion = try await ExtractorVision(detector: detector).extraer(de: video, fpsMaximo: 30, rango: nil)

        #expect(Set(detector.orientacionesRecibidas) == [.up])
        let cadera = try #require(extraccion.muestras.first?.articulaciones[.leftHip]?.ubicacion)
        #expect(cadera == detector.cadera)
    }

    @Test("Un detector que no sabe de giros (como los de los tests anteriores) no gira nada")
    func detectorSinGiro() async throws {
        let carpeta = try carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let video = try await VideosDePrueba.crear(en: carpeta, segundos: 1, fps: 10)
        let persona: [VNHumanBodyPoseObservation.JointName: PuntoDetectado] = [.leftHip: PuntoDetectado(ubicacion: CGPoint(x: 0.3, y: 0.6), confianza: 0.9)]

        let extraccion = try await ExtractorVision(detector: DetectorFijo(personas: [persona])).extraer(de: video, fpsMaximo: 30, rango: nil)

        #expect(extraccion.muestras.first?.articulaciones[.leftHip]?.ubicacion == CGPoint(x: 0.3, y: 0.6))
    }
}
