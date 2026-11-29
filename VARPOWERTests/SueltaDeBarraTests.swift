import CoreData
import CoreGraphics
import Foundation
import Testing
@testable import VARPOWER

/// Peso muerto sintético a 30 fps: tobillos en y = 0.05, hombros 0.30 sobre la cadera (escala 0.30).
/// Con la barra en el piso las muñecas están en 0.20 (0.5 escalas sobre los tobillos).
private struct Tramo {
    let segundos: Double
    let cadera: Double
    let barra: Double
}

private func secuencia(desde: (cadera: Double, barra: Double), _ tramos: [Tramo]) -> [Fotograma] {
    var resultado: [Fotograma] = []
    var t = 0.0
    var actual = desde
    for tramo in tramos {
        let cuadros = max(1, Int((tramo.segundos * 30).rounded()))
        for i in 1...cuadros {
            let k = Double(i) / Double(cuadros)
            let cadera = actual.cadera + (tramo.cadera - actual.cadera) * k
            let barra = actual.barra + (tramo.barra - actual.barra) * k
            t += 1.0 / 30
            let puntos: [NombreArticulacion: CGPoint] = [
                .hombroIzquierdo: CGPoint(x: 0.5, y: cadera + 0.30),
                .caderaIzquierda: CGPoint(x: 0.5, y: cadera),
                .rodillaIzquierda: CGPoint(x: 0.5, y: (cadera + 0.05) / 2),
                .tobilloIzquierdo: CGPoint(x: 0.5, y: 0.05),
                .muñecaIzquierda: CGPoint(x: 0.5, y: barra)
            ]
            resultado.append(Fotograma(timestamp: t, puntos: puntos, confianzas: puntos.mapValues { _ in 0.9 }))
        }
        actual = (tramo.cadera, tramo.barra)
    }
    return resultado
}

private let agarre = Tramo(segundos: 1, cadera: 0.40, barra: 0.20)
private let lockout = [Tramo(segundos: 1, cadera: 0.60, barra: 0.50), Tramo(segundos: 0.8, cadera: 0.60, barra: 0.50)]
private let bajada = [Tramo(segundos: 0.6, cadera: 0.40, barra: 0.20), Tramo(segundos: 0.8, cadera: 0.40, barra: 0.20)]
/// Manos a 0.5 escalas por encima de la cadera con el atleta de pie.
private let paradoConLasManosArriba = [Tramo(segundos: 0.4, cadera: 0.55, barra: 0.70), Tramo(segundos: 1, cadera: 0.55, barra: 0.70)]

@Suite("Barra soltada")
struct SueltaDeBarraTests {
    private let inicio = (cadera: 0.40, barra: 0.20)

    @Test("Soltar la barra durante la subida anula, aunque el levantamiento no se complete")
    func sueltaEnLaSubida() throws {
        let datos = secuencia(desde: inicio, [agarre, Tramo(segundos: 0.3, cadera: 0.45, barra: 0.25)] + paradoConLasManosArriba)

        let evaluacion = try evaluarIntento(.pesoMuerto, secuencia: datos).get()

        #expect(!evaluacion.validacion.esValido)
        let suelta = try #require(evaluacion.suelta)
        #expect(abs(suelta.alturaSobreLaCadera - 0.5) < 0.02)
        #expect(suelta.tiempo > 1.3 && suelta.tiempo < 1.8, "t = \(suelta.tiempo)")
        #expect(evaluacion.validacion.violaciones == [.barraSoltada(alturaSobreLaCadera: suelta.alturaSobreLaCadera)])
    }

    @Test("Soltar la barra en el lockout y levantar las manos anula, aunque la curva parezca completa")
    func sueltaEnElLockout() throws {
        let datos = secuencia(desde: inicio, [agarre] + lockout + [Tramo(segundos: 0.3, cadera: 0.60, barra: 0.75), Tramo(segundos: 0.6, cadera: 0.60, barra: 0.75)] + bajada)

        let evaluacion = try evaluarIntento(.pesoMuerto, secuencia: datos).get()

        #expect(evaluacion.suelta != nil)
        #expect(!evaluacion.validacion.esValido)
    }

    @Test("Un levantamiento normal no tiene sueltas")
    func levantamientoNormal() throws {
        let datos = secuencia(desde: inicio, [agarre] + lockout + bajada)

        #expect(detectarSueltaDeBarra(datos).isEmpty)
        let evaluacion = try evaluarIntento(.pesoMuerto, secuencia: datos).get()
        #expect(evaluacion.suelta == nil)
    }

    @Test("Después de apoyar la barra, lo que el atleta haga con las manos no cuenta")
    func manosArribaDespuesDeApoyar() throws {
        let datos = secuencia(desde: inicio, [agarre] + lockout + bajada + paradoConLasManosArriba)

        let evaluacion = try evaluarIntento(.pesoMuerto, secuencia: datos).get()

        #expect(evaluacion.suelta == nil)
    }

    @Test("Apoyar la barra solo un instante y pararse tampoco es una suelta")
    func apoyoBreve() {
        let apoyoCorto = [Tramo(segundos: 0.6, cadera: 0.40, barra: 0.20), Tramo(segundos: 0.2, cadera: 0.40, barra: 0.20)]
        let datos = secuencia(desde: inicio, [agarre] + lockout + apoyoCorto + paradoConLasManosArriba)

        #expect(detectarSueltaDeBarra(datos).isEmpty)
    }

    @Test("Acomodarse antes de tirar no anula si después se hace el levantamiento completo")
    func acomodarseAntes() throws {
        let volver = [Tramo(segundos: 0.5, cadera: 0.40, barra: 0.20)]
        let datos = secuencia(desde: inicio, [agarre] + paradoConLasManosArriba + volver + [agarre] + lockout + bajada)

        let evaluacion = try evaluarIntento(.pesoMuerto, secuencia: datos).get()

        #expect(evaluacion.suelta == nil)
        #expect(evaluacion.segmento.inicio > 2)
    }

    @Test("Sin haber agarrado la barra, tener las manos arriba no significa nada")
    func sinAgarre() {
        let datos = secuencia(desde: (cadera: 0.55, barra: 0.70), paradoConLasManosArriba)

        #expect(detectarSueltaDeBarra(datos).isEmpty)
    }

    @Test("Un salto de detección corto no cuenta como suelta")
    func saltoDeDeteccion() {
        let salto = [Tramo(segundos: 0.03, cadera: 0.45, barra: 0.70), Tramo(segundos: 0.15, cadera: 0.45, barra: 0.70), Tramo(segundos: 0.03, cadera: 0.45, barra: 0.25)]
        let datos = secuencia(desde: inicio, [agarre] + salto + lockout + bajada)

        #expect(detectarSueltaDeBarra(datos).isEmpty)
    }

    @Test("Manos apenas sobre la cadera, bajo el margen, no anulan")
    func bajoElMargen() {
        // 0.06 / 0.30 = 0.2 escalas sobre la cadera (umbral 0.30).
        let datos = secuencia(desde: inicio, [agarre, Tramo(segundos: 0.4, cadera: 0.50, barra: 0.56), Tramo(segundos: 1, cadera: 0.50, barra: 0.56)])

        #expect(detectarSueltaDeBarra(datos).isEmpty)
    }

    @Test("La suelta solo se busca en peso muerto y dentro del rango elegido")
    func soloPesoMuertoYDentroDelRango() {
        let datos = secuencia(desde: inicio, [agarre, Tramo(segundos: 0.3, cadera: 0.45, barra: 0.25)] + paradoConLasManosArriba)

        if case .success(let evaluacion) = evaluarIntento(.sentadilla, secuencia: datos) {
            #expect(evaluacion.suelta == nil)
        }
        if case .success(let evaluacion) = evaluarIntento(.pesoMuerto, secuencia: datos, rango: 0...1.2) {
            #expect(evaluacion.suelta == nil)
        }
    }

    // MARK: - Datos reales

    @Test("Video real nulo: se detecta la suelta alrededor de los 3.3 s")
    func videoRealNulo() throws {
        let datos = DatosRealesCompletos.fotogramas(DatosRealesCompletos.pesoMuertoBarraSoltada)

        let evaluacion = try evaluarIntento(.pesoMuerto, secuencia: datos).get()

        let suelta = try #require(evaluacion.suelta)
        #expect(suelta.tiempo > 3.1 && suelta.tiempo < 3.7, "t = \(suelta.tiempo)")
        #expect(suelta.alturaSobreLaCadera > 0.6, "altura = \(suelta.alturaSobreLaCadera)")
        #expect(!evaluacion.validacion.esValido)
    }

    @Test("Video real válido: ni nulo por la barra ni marcado para revisar")
    func videoRealValido() throws {
        let datos = DatosRealesCompletos.fotogramas(DatosRealesCompletos.pesoMuertoDeFrente)

        let evaluacion = try evaluarIntento(.pesoMuerto, secuencia: datos).get()

        #expect(evaluacion.suelta == nil)
        #expect(evaluacion.validacion.advertencias.isEmpty, "\(evaluacion.validacion.advertencias)")
        #expect(!evaluacion.validacion.violaciones.contains { if case .barraSoltada = $0 { return true }; return false })
    }

    @Test("La pantalla visual muestra la suelta, con su marca en el momento")
    func pantallaVisual() throws {
        let extraccion = DatosRealesCompletos.extraccion(DatosRealesCompletos.pesoMuertoBarraSoltada)

        let modelo = ModeloDeAnalisisVisual(extraccion: extraccion, tipo: .pesoMuerto)

        #expect(modelo.resumen.contains("Soltaste la barra"))
        #expect(modelo.marcas.map(\.titulo) == ["Barra soltada"])
        #expect(modelo.velocidadDeBajada == nil)
    }

    @Test("La pantalla visual tampoco da veredicto si se pierde la señal")
    func pantallaVisualConHueco() {
        // La sentadilla real, quitando un segundo de mediciones justo en la bajada.
        let filas = DatosReales.sentadillaValida.filter { $0[0] < 1.0 || $0[0] > 2.0 }

        let modelo = ModeloDeAnalisisVisual(extraccion: DatosReales.extraccion(filas), tipo: .sentadilla)

        #expect(modelo.validacion == nil)
        #expect(modelo.resumen.contains("medio segundo"))
    }
}

@MainActor
@Suite("Análisis de un peso muerto nulo real", .serialized)
struct AnalisisDeBarraSoltadaTests {

    @Test("Se guarda como intento inválido con la violación de la barra soltada")
    func seGuardaComoNulo() async throws {
        let context = PersistenceController(inMemory: true).container.viewContext
        let carpeta = FileManager.default.temporaryDirectory.appending(path: "SueltaTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let videoService = VideoService(context: context, directorio: carpeta.appending(path: "Videos"), medidor: MedidorDePrueba())
        let atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "suelta@test.com"
        atleta.passwordHash = "hash"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 80
        try context.save()
        let origen = carpeta.appending(path: "origen.mov")
        try Data("video".utf8).write(to: origen)
        let video = try await videoService.importarVideo(desde: origen, de: atleta, moverArchivo: true)
        let extraccion = DatosRealesCompletos.extraccion(DatosRealesCompletos.pesoMuertoBarraSoltada)
        let analizador = AnalizarVideoService(context: context, videoService: videoService, extractor: ExtractorFalso(extraccion: extraccion))

        let resultado = try await analizador.analizar(video, tipo: .pesoMuerto)

        #expect(!resultado.validacion.esValido)
        let intento = try #require(video.intento)
        #expect(!intento.esValido)
        let guardadas = AnalisisService(context: context).obtenerViolaciones(de: intento)
        #expect(guardadas == resultado.validacion.violaciones)
    }
}
