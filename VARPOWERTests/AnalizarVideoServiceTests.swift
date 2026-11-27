import CoreData
import Foundation
import Testing
import Vision
@testable import VARPOWER

/// Caso de uso completo con un extractor falso que entrega poses sintéticas
/// (los videos de prueba no tienen personas, y Vision no corre en el simulador).
nonisolated struct ExtractorFalso: ExtractorDePoses {
    let extraccion: ExtraccionDePoses
    /// Duración del video simulado. Si se indica, el extractor imita al real: con un rango solo "analiza"
    /// (a 30 cuadros por segundo) los cuadros de ese tramo, y las muestras fuera del rango no aparecen.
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

    // MARK: - Ayudas

    /// Video ya importado (el contenido del archivo no importa: lo "lee" el extractor falso).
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

    /// Una sentadilla de 5 cuadros: la cadera baja hasta `caderaMinima` y sube. La rodilla está en y = 0.30,
    /// así que con 0.20 llega a la profundidad y con 0.40 no.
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

    // MARK: - Camino feliz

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
        #expect(abs(deficit - 0.10 / 0.30) < 0.01)   // faltó (0.40 - 0.30) / escala 0.30
    }

    @Test("Analizar de nuevo reemplaza el análisis anterior")
    func reAnalisis() async throws {
        let video = try await videoImportado()
        try await servicio(sentadilla(caderaMinima: 0.40)).analizar(video, tipo: .sentadilla)

        try await servicio(sentadilla(caderaMinima: 0.20)).analizar(video, tipo: .sentadilla)

        #expect(try context.count(for: Intento.fetchRequest()) == 1)
        #expect(video.intento?.esValido == true)
    }

    // MARK: - Videos que no sirven (no se guarda nada)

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
        // Solo se ve la cadera: no hay hombros ni rodillas para medir la sentadilla.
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

// MARK: - Recorte automático dentro del caso de uso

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

    /// Tramo de altura de cadera (en escalas corporales, entre `desde` y `hasta`) con interpolación suave.
    private struct Tramo { let segundos: Double; let desde: Double; let hasta: Double }

    /// Extracción sintética a 30 fps. La escala corporal es 0.3, la rodilla está en y = 0.45 (1.5 escalas),
    /// así que una cadera por debajo de 1.5 es una sentadilla con profundidad.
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

    /// 3 s de pie, sentadilla correcta (de 2.0 a 1.0 y de vuelta, entre 3.0 s y 6.0 s) y `sobrante` de cosas posteriores.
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
        Tramo(segundos: 0.25, desde: 2, hasta: 1.6),   // se agacha rápido a soltar el peso
        Tramo(segundos: 0.5, desde: 1.6, hasta: 1.6),
        Tramo(segundos: 0.6, desde: 1.6, hasta: 2)
    ]

    @Test("Un video sin recortar, con movimiento posterior, se analiza bien y se guarda el tramo")
    func videoSinRecortarEsValido() async throws {
        let video = try await videoImportado()

        let resultado = try await servicio(videoSinRecortar(sobrante: agachadaPosterior)).analizar(video, tipo: .sentadilla)

        #expect(resultado.validacion.esValido, "Violaciones inesperadas: \(resultado.validacion.violaciones)")
        #expect(resultado.segmento.inicio > 2.5 && resultado.segmento.inicio < 3.3)   // el descenso empieza en 3.0 s
        #expect(resultado.segmento.fin > 5.8 && resultado.segmento.fin < 6.5)         // el lockout es a los 6.0 s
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
        // Dos sentadillas de 3.4 s cada una: la primera llega a 1.1 y la segunda, más profunda, a 0.8.
        func repeticion(fondo: Double) -> [Tramo] {
            [Tramo(segundos: 1.0, desde: 2, hasta: 2), Tramo(segundos: 1.2, desde: 2, hasta: fondo), Tramo(segundos: 1.2, desde: fondo, hasta: 2)]
        }
        let dosRepeticiones = extraccion(repeticion(fondo: 1.1) + repeticion(fondo: 0.8) + [Tramo(segundos: 1, desde: 2, hasta: 2)])

        let sinRango = try await servicio(dosRepeticiones).analizar(video, tipo: .sentadilla)
        let soloLaPrimera = try await servicio(dosRepeticiones).analizar(video, tipo: .sentadilla, rango: 0...3.4)

        #expect(sinRango.segmento.repeticionesDetectadas == 2)
        #expect(sinRango.segmento.tiempoDelExtremo > 4.0)          // la profunda
        #expect(soloLaPrimera.segmento.tiempoDelExtremo < 3.4)     // la del rango pedido
    }

    @Test("El recorte manual descarta las partes donde el atleta ni siquiera está en cuadro")
    func rangoManualIgnoraLoQueNoSeVe() async throws {
        let video = try await videoImportado()
        // 12 s sin nadie en cuadro (acomodando la cámara) y después una sentadilla de 6 s (de 12 s a 18 s).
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

        // Sin recorte, el atleta aparece en un tercio del video: no hay suficiente para confiar.
        await #expect(throws: ErrorDeAnalisis.personaNoDetectada) {
            try await analizador.analizar(video, tipo: .sentadilla)
        }
        // Con el recorte manual del tramo donde sí está, se analiza normalmente.
        let resultado = try await analizador.analizar(video, tipo: .sentadilla, rango: 11.5...18)

        #expect(resultado.validacion.esValido, "Violaciones inesperadas: \(resultado.validacion.violaciones)")
        #expect(resultado.segmento.inicio >= 11.5)
    }

    @Test("El resumen informa el tramo analizado y avisa de varias repeticiones")
    func resumenConTramo() throws {
        let segmento = SegmentoDeIntento(inicio: 3.0, fin: 6.2, tiempoDelExtremo: 4.5, recorrido: 1, ascensoCompleto: true, repeticionesDetectadas: 3)
        let resultado = ResultadoDelAnalisis(
            validacion: ResultadoValidacion(esValido: true, violaciones: [], fotogramasDestacados: []),
            segmento: segmento,
            duracionDelVideo: 10
        )

        #expect(resultado.resumen.contains("3.0 s a 6.2 s"))
        #expect(resultado.resumen.contains("de 10.0 s"))
        #expect(resultado.resumen.contains("3 repeticiones"))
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
        let valido = ResultadoValidacion(esValido: true, violaciones: [], fotogramasDestacados: [])
        let invalido = ResultadoValidacion(esValido: false, violaciones: [.reboteEnFondo, .bloqueoIncompleto(anguloDetectado: 150)], fotogramasDestacados: [])

        #expect(valido.resumen.contains("válido"))
        #expect(invalido.resumen.contains("inválido"))
        #expect(invalido.resumen.components(separatedBy: "•").count == 3)   // una viñeta por violación
    }

    @Test("Los tres levantamientos tienen nombre para mostrar")
    func nombres() {
        #expect(TipoLevantamiento.todos.map(\.nombre) == ["Sentadilla", "Press de banca", "Peso muerto"])
    }
}
