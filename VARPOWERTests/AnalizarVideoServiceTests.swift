import CoreData
import Foundation
import Testing
import Vision
@testable import VARPOWER

/// Caso de uso completo con un extractor falso que entrega poses sintéticas
/// (los videos de prueba no tienen personas, y Vision no corre en el simulador).
nonisolated struct ExtractorFalso: ExtractorDePoses {
    let extraccion: ExtraccionDePoses
    func extraer(de url: URL, fpsMaximo: Double) async throws -> ExtraccionDePoses { extraccion }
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

        #expect(resultado.esValido)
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

        #expect(!resultado.esValido)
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
            nonisolated func extraer(de url: URL, fpsMaximo: Double) async throws -> ExtraccionDePoses {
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

@Suite("Descripción de violaciones")
struct DescripcionDeViolacionTests {

    @Test("Cada violación explica el valor medido en español")
    func descripciones() {
        #expect(ViolacionRegla.profundidadInsuficiente(deficit: 0.25).descripcion.contains("25%"))
        #expect(ViolacionRegla.gluteosDespegados(diferenciaAltura: 0.18).descripcion.contains("18%"))
        #expect(ViolacionRegla.sinPausaEnPecho(tiempoReal: 0.4).descripcion.contains("0.4 s"))
        #expect(ViolacionRegla.bloqueoIncompleto(anguloDetectado: 153).descripcion.contains("153°"))
        #expect(ViolacionRegla.perdidaDeControl(velocidadPico: 4.2).descripcion.contains("4.2"))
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
