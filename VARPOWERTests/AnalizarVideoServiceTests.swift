import CoreData
import Foundation
import Testing
import Vision
@testable import VARPOWER

nonisolated struct ExtractorFalso: ExtractorDePoses {
    let extraccion: ExtraccionDePoses
    var duracion: TimeInterval?

    func extraer(de url: URL, fpsMaximo: Double, rango: ClosedRange<TimeInterval>?) async throws -> ExtraccionDePoses {
        guard let rango, let duracion else { return extraccion }
        let desde = max(rango.lowerBound, 0)
        let hasta = min(rango.upperBound, duracion)
        return ExtraccionDePoses(
            muestras: extraccion.muestras.filter { rango.contains($0.timestamp) },
            cuadrosAnalizados: Int(((hasta - desde) * 30).rounded())
        )
    }
}

nonisolated struct MedidorDePrueba: MedidorDeVideo {
    func duracion(de url: URL) async -> Double? { 5 }
}

@MainActor
@Suite("Tests de AnalizarVideoService", .serialized)
struct AnalizarVideoServiceTests {

    let context: NSManagedObjectContext
    let atleta: Atleta
    let carpeta: URL
    let videoService: VideoService

    init() throws {
        context = PersistenceController(inMemory: true).container.viewContext
        carpeta = FileManager.default.temporaryDirectory.appending(path: "AnalizarVideoTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        videoService = VideoService(context: context, directorio: carpeta.appending(path: "Videos"), medidor: MedidorDePrueba())

        atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "analisis@test.com"
        atleta.passwordHash = "hash"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 80
        try context.save()
    }

    private func videoImportado() async throws -> Video {
        let origen = carpeta.appending(path: "origen-\(UUID().uuidString).mov")
        try Data("video".utf8).write(to: origen)
        return try await videoService.importarVideo(desde: origen, de: atleta, moverArchivo: true)
    }

    private func servicio(_ extraccion: ExtraccionDePoses) -> AnalizarVideoService {
        AnalizarVideoService(context: context, videoService: videoService, extractor: ExtractorFalso(extraccion: extraccion))
    }

    private func punto(_ x: Double, _ y: Double) -> PuntoDetectado {
        PuntoDetectado(ubicacion: CGPoint(x: x, y: y), confianza: 0.9)
    }

    private func sentadilla(caderaMinima: Double) -> ExtraccionDePoses {
        let alturas = [0.60, 0.50, caderaMinima, 0.50, 0.60]
        let muestras = alturas.enumerated().map { indice, caderaY in
            MuestraDePose(timestamp: Double(indice) * 0.2, articulaciones: [
                .leftHip: punto(0.48, caderaY), .rightHip: punto(0.52, caderaY),
                .leftKnee: punto(0.48, 0.30), .rightKnee: punto(0.52, 0.30),
                .leftShoulder: punto(0.48, caderaY + 0.30), .rightShoulder: punto(0.52, caderaY + 0.30)
            ])
        }
        return ExtraccionDePoses(muestras: muestras, cuadrosAnalizados: muestras.count)
    }

    @Test("Una sentadilla correcta se guarda como válida")
    func sentadillaValida() async throws {
        let video = try await videoImportado()

        let resultado = try await servicio(sentadilla(caderaMinima: 0.20)).analizar(video, tipo: .sentadilla)

        #expect(resultado.validacion.esValido)
        #expect(video.estaAnalizado)
        let intento = try #require(video.intento)
        #expect(intento.esValido)
        #expect(intento.tipoLevantamiento == "sentadilla")
        #expect(intento.violaciones?.count == 0)
    }

    @Test("Una sentadilla sin profundidad se guarda como inválida con el valor medido")
    func sentadillaSinProfundidad() async throws {
        let video = try await videoImportado()

        let resultado = try await servicio(sentadilla(caderaMinima: 0.40)).analizar(video, tipo: .sentadilla)

        #expect(!resultado.validacion.esValido)
        let intento = try #require(video.intento)
        let guardadas = ViolacionMapper.violacionesDeDominio(intento.violaciones)
        let violacion = try #require(guardadas.first)
        guard case .profundidadInsuficiente(let deficit) = violacion else {
            Issue.record("Se esperaba .profundidadInsuficiente, se obtuvo \(guardadas)")
            return
        }
        #expect(abs(deficit - 0.10 / 0.30) < 0.01)
    }

    @Test("Analizar de nuevo reemplaza el análisis anterior")
    func reAnalisis() async throws {
        let video = try await videoImportado()
        try await servicio(sentadilla(caderaMinima: 0.40)).analizar(video, tipo: .sentadilla)

        try await servicio(sentadilla(caderaMinima: 0.20)).analizar(video, tipo: .sentadilla)

        #expect(try context.count(for: Intento.fetchRequest()) == 1)
        #expect(video.intento?.esValido == true)
    }

    private func verificarQueNoSeGuardoNada(_ video: Video) throws {
        #expect(video.intento == nil)
        #expect(!video.estaAnalizado)
        #expect(try context.count(for: Intento.fetchRequest()) == 0)
    }

    @Test("Con muy pocos cuadros con persona se rechaza")
    func pocosCuadros() async throws {
        let video = try await videoImportado()
        let poca = ExtraccionDePoses(muestras: Array(sentadilla(caderaMinima: 0.2).muestras.prefix(3)), cuadrosAnalizados: 3)

        await #expect(throws: ErrorDeAnalisis.personaNoDetectada) {
            try await servicio(poca).analizar(video, tipo: .sentadilla)
        }
        try verificarQueNoSeGuardoNada(video)
    }

    @Test("Si el atleta aparece en menos de la mitad de los cuadros se rechaza")
    func bajaProporcion() async throws {
        let video = try await videoImportado()
        let dispersa = ExtraccionDePoses(muestras: sentadilla(caderaMinima: 0.2).muestras, cuadrosAnalizados: 50)

        await #expect(throws: ErrorDeAnalisis.personaNoDetectada) {
            try await servicio(dispersa).analizar(video, tipo: .sentadilla)
        }
        try verificarQueNoSeGuardoNada(video)
    }

    @Test("Si el motor no puede medir las articulaciones se rechaza en vez de guardar un veredicto falso")
    func datosInsuficientes() async throws {
        let video = try await videoImportado()
        let soloCadera = (0..<6).map {
            MuestraDePose(timestamp: Double($0) * 0.2, articulaciones: [.leftHip: punto(0.5, 0.5), .rightHip: punto(0.5, 0.5)])
        }

        await #expect(throws: ErrorDeAnalisis.datosInsuficientes) {
            try await servicio(ExtraccionDePoses(muestras: soloCadera, cuadrosAnalizados: 6)).analizar(video, tipo: .sentadilla)
        }
        try verificarQueNoSeGuardoNada(video)
    }

    @Test("Si el archivo del video ya no está, se informa")
    func archivoFaltante() async throws {
        let video = try await videoImportado()
        try FileManager.default.removeItem(at: videoService.urlDelArchivo(de: video))

        await #expect(throws: ErrorDeAnalisis.archivoNoEncontrado) {
            try await servicio(sentadilla(caderaMinima: 0.2)).analizar(video, tipo: .sentadilla)
        }
        try verificarQueNoSeGuardoNada(video)
    }

    @Test("Un error del extractor se propaga")
    func errorDelExtractor() async throws {
        struct ExtractorQueFalla: ExtractorDePoses {
            nonisolated func extraer(de url: URL, fpsMaximo: Double, rango: ClosedRange<TimeInterval>?) async throws -> ExtraccionDePoses {
                throw ErrorDeExtraccion.visionNoDisponible("falla simulada")
            }
        }
        let video = try await videoImportado()
        let servicio = AnalizarVideoService(context: context, videoService: videoService, extractor: ExtractorQueFalla())

        await #expect(throws: ErrorDeExtraccion.self) {
            try await servicio.analizar(video, tipo: .sentadilla)
        }
        try verificarQueNoSeGuardoNada(video)
    }
}

@MainActor
@Suite("AnalizarVideoService: recorte automático", .serialized)
struct RecorteAutomaticoEnElAnalisisTests {

    let context: NSManagedObjectContext
    let atleta: Atleta
    let carpeta: URL
    let videoService: VideoService

    init() throws {
        context = PersistenceController(inMemory: true).container.viewContext
        carpeta = FileManager.default.temporaryDirectory.appending(path: "RecorteTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        videoService = VideoService(context: context, directorio: carpeta.appending(path: "Videos"), medidor: MedidorDePrueba())

        atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "recorte@test.com"
        atleta.passwordHash = "hash"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 80
        try context.save()
    }

    private func videoImportado() async throws -> Video {
        let origen = carpeta.appending(path: "origen-\(UUID().uuidString).mov")
        try Data("video".utf8).write(to: origen)
        return try await videoService.importarVideo(desde: origen, de: atleta, moverArchivo: true)
    }

    private func servicio(_ extraccion: ExtraccionDePoses) -> AnalizarVideoService {
        AnalizarVideoService(context: context, videoService: videoService, extractor: ExtractorFalso(extraccion: extraccion))
    }

    private struct Tramo { let segundos: Double; let desde: Double; let hasta: Double }

    private func extraccion(_ tramos: [Tramo]) -> ExtraccionDePoses {
        var muestras: [MuestraDePose] = []
        var inicio = 0.0
        for tramo in tramos {
            let cuadros = Int((tramo.segundos * 30).rounded())
            for k in 0..<cuadros {
                let fraccion = Double(k) / Double(cuadros)
                let altura = tramo.desde + (tramo.hasta - tramo.desde) * 0.5 * (1 - cos(.pi * fraccion))
                let cadera = altura * 0.3
                func punto(_ x: Double, _ y: Double) -> PuntoDetectado { PuntoDetectado(ubicacion: CGPoint(x: x, y: y), confianza: 0.9) }
                muestras.append(MuestraDePose(timestamp: inicio + Double(k) / 30, articulaciones: [
                    .leftHip: punto(0.48, cadera), .rightHip: punto(0.52, cadera),
                    .leftShoulder: punto(0.48, cadera + 0.3), .rightShoulder: punto(0.52, cadera + 0.3),
                    .leftKnee: punto(0.48, 0.45), .rightKnee: punto(0.52, 0.45)
                ]))
            }
            inicio += tramo.segundos
        }
        return ExtraccionDePoses(muestras: muestras, cuadrosAnalizados: muestras.count)
    }

    private func videoSinRecortar(sobrante: [Tramo]) -> ExtraccionDePoses {
        extraccion([
            Tramo(segundos: 3, desde: 2, hasta: 2),
            Tramo(segundos: 1.5, desde: 2, hasta: 1),
            Tramo(segundos: 0.3, desde: 1, hasta: 1),
            Tramo(segundos: 1.2, desde: 1, hasta: 2)
        ] + sobrante)
    }

    private let agachadaPosterior = [
        Tramo(segundos: 0.5, desde: 2, hasta: 2),
        Tramo(segundos: 0.25, desde: 2, hasta: 1.6),
        Tramo(segundos: 0.5, desde: 1.6, hasta: 1.6),
        Tramo(segundos: 0.6, desde: 1.6, hasta: 2)
    ]

    @Test("Un video sin recortar, con movimiento posterior, se analiza bien y se guarda el tramo")
    func videoSinRecortarEsValido() async throws {
        let video = try await videoImportado()

        let resultado = try await servicio(videoSinRecortar(sobrante: agachadaPosterior)).analizar(video, tipo: .sentadilla)

        #expect(resultado.validacion.esValido, "Violaciones inesperadas: \(resultado.validacion.violaciones)")
        #expect(resultado.segmento.inicio > 2.5 && resultado.segmento.inicio < 3.3)
        #expect(resultado.segmento.fin > 5.8 && resultado.segmento.fin < 6.5)
        let intento = try #require(video.intento)
        #expect(intento.inicioSegundos == resultado.segmento.inicio)
        #expect(intento.finSegundos == resultado.segmento.fin)
    }

    @Test("El movimiento posterior al lockout no cuenta como rebote ni siquiera sin recorte (el problema original)")
    func elProblemaOriginal() {
        let fotogramas = TraductorDePose.fotogramas(de: videoSinRecortar(sobrante: agachadaPosterior))

        #expect(validarSentadilla(fotogramas).esValido)
    }

    @Test("Un video donde no hay movimiento se rechaza con un mensaje claro")
    func sinMovimiento() async throws {
        let video = try await videoImportado()
        let quieto = extraccion([Tramo(segundos: 4, desde: 2, hasta: 2)])

        await #expect(throws: ErrorDeAnalisis.movimientoNoDetectado(.sentadilla)) {
            try await servicio(quieto).analizar(video, tipo: .sentadilla)
        }
        #expect(video.intento == nil)
    }

    @Test("Un video que termina antes de completar la subida se rechaza")
    func ascensoIncompleto() async throws {
        let video = try await videoImportado()
        let cortado = extraccion([
            Tramo(segundos: 2, desde: 2, hasta: 2), Tramo(segundos: 1.5, desde: 2, hasta: 1),
            Tramo(segundos: 0.3, desde: 1, hasta: 1), Tramo(segundos: 0.6, desde: 1, hasta: 1.5)
        ])

        await #expect(throws: ErrorDeAnalisis.ascensoIncompleto) {
            try await servicio(cortado).analizar(video, tipo: .sentadilla)
        }
        #expect(video.intento == nil)
    }

    @Test("El recorte manual del atleta limita dónde se busca")
    func conRangoManual() async throws {
        let video = try await videoImportado()
        func repeticion(fondo: Double) -> [Tramo] {
            [Tramo(segundos: 1.0, desde: 2, hasta: 2), Tramo(segundos: 1.2, desde: 2, hasta: fondo), Tramo(segundos: 1.2, desde: fondo, hasta: 2)]
        }
        let dosRepeticiones = extraccion(repeticion(fondo: 1.1) + repeticion(fondo: 0.8) + [Tramo(segundos: 1, desde: 2, hasta: 2)])

        let sinRango = try await servicio(dosRepeticiones).analizar(video, tipo: .sentadilla)
        let soloLaPrimera = try await servicio(dosRepeticiones).analizar(video, tipo: .sentadilla, rango: 0...3.4)

        #expect(sinRango.segmento.repeticionesDetectadas == 2)
        #expect(sinRango.segmento.tiempoDelExtremo > 4.0)
        #expect(soloLaPrimera.segmento.tiempoDelExtremo < 3.4)
    }

    @Test("El recorte manual descarta las partes donde el atleta ni siquiera está en cuadro")
    func rangoManualIgnoraLoQueNoSeVe() async throws {
        let video = try await videoImportado()
        let sentadilla = extraccion([
            Tramo(segundos: 0.5, desde: 2, hasta: 2), Tramo(segundos: 1.5, desde: 2, hasta: 1),
            Tramo(segundos: 0.3, desde: 1, hasta: 1), Tramo(segundos: 1.2, desde: 1, hasta: 2),
            Tramo(segundos: 2.5, desde: 2, hasta: 2)
        ])
        let conPreludio = ExtraccionDePoses(
            muestras: sentadilla.muestras.map { MuestraDePose(timestamp: $0.timestamp + 12, articulaciones: $0.articulaciones) },
            cuadrosAnalizados: 18 * 30
        )
        let extractor = ExtractorFalso(extraccion: conPreludio, duracion: 18)
        let analizador = AnalizarVideoService(context: context, videoService: videoService, extractor: extractor)

        await #expect(throws: ErrorDeAnalisis.personaNoDetectada) {
            try await analizador.analizar(video, tipo: .sentadilla)
        }
        let resultado = try await analizador.analizar(video, tipo: .sentadilla, rango: 11.5...18)

        #expect(resultado.validacion.esValido, "Violaciones inesperadas: \(resultado.validacion.violaciones)")
        #expect(resultado.segmento.inicio >= 11.5)
    }
}

@Suite("Descripción de violaciones")
struct DescripcionDeViolacionTests {

    @Test("Cada violación explica el valor medido en español")
    func descripciones() {
        #expect(ViolacionRegla.profundidadInsuficiente(deficit: 0.25).descripcion.contains("25%"))
        #expect(ViolacionRegla.gluteosDespegados(diferenciaAltura: 0.18).descripcion.contains("18%"))
        #expect(ViolacionRegla.sinPausaEnPecho(tiempoReal: 0.4).descripcion.contains("0.4 s"))
        #expect(ViolacionRegla.bloqueoIncompleto(anguloDetectado: 153).descripcion.contains("153°"))
        #expect(ViolacionRegla.barraSoltada(alturaSobreLaCadera: 0.8).descripcion.contains("Soltaste la barra"))
        #expect(!ViolacionRegla.reboteEnFondo.descripcion.isEmpty)
        #expect(!ViolacionRegla.datosInsuficientes.descripcion.isEmpty)
    }

    @Test("El resumen distingue levantamientos válidos e inválidos")
    func resumen() {
        let valido = ResultadoValidacion.conFaltas([])
        let invalido = ResultadoValidacion.conFaltas([.reboteEnFondo, .bloqueoIncompleto(anguloDetectado: 150)])

        #expect(valido.resumen.contains("válido"))
        #expect(invalido.resumen.contains("inválido"))
        #expect(invalido.resumen.components(separatedBy: "•").count == 3)
    }

    @Test("Los tres levantamientos tienen nombre para mostrar")
    func nombres() {
        #expect(TipoLevantamiento.todos.map(\.nombre) == ["Sentadilla", "Press de banca", "Peso muerto"])
    }
}
