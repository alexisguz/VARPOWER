import CoreData
import Foundation
import Testing
@testable import VARPOWER

/// Peso muerto y press de banca contra posiciones reales (ver `DatosRealesCompletos`).
@Suite("Peso muerto y banca reales")
struct PesoMuertoYBancaRealesTests {

    private let pesoMuerto = DatosRealesCompletos.fotogramas(DatosRealesCompletos.pesoMuertoDeFrente)
    private let banca = DatosRealesCompletos.fotogramas(DatosRealesCompletos.bancaConElBrazoTapado)

    // MARK: - Peso muerto

    @Test("Peso muerto real: el recorte encuentra el levantamiento y no el salto del final")
    func pesoMuertoSegmento() throws {
        let tramo = try segmentar(.pesoMuerto, secuencia: pesoMuerto).get()

        // Cuadros del video: la barra despega a los ~3 s, el lockout va de ~9 a ~11.5 s y la barra toca el piso a los ~12 s.
        #expect(tramo.inicio > 2.0 && tramo.inicio < 4.0, "inicio = \(tramo.inicio)")
        #expect(tramo.fin > 11.0 && tramo.fin < 12.6, "fin = \(tramo.fin)")
        #expect(tramo.tiempoDelExtremo > 8.0 && tramo.tiempoDelExtremo < 11.6, "lockout = \(tramo.tiempoDelExtremo)")
        #expect(tramo.repeticionesDetectadas == 1)
        #expect(tramo.ascensoCompleto)
    }

    @Test("Peso muerto real: la barra se ve todo el tiempo, así que se puede analizar")
    func pesoMuertoSenalContinua() throws {
        let tramo = try segmentar(.pesoMuerto, secuencia: pesoMuerto).get()

        #expect(tramo.huecoMaximoDeLaSenal <= ParametrosDeSegmentacion.porDefecto.huecoMaximoAceptable, "hueco = \(tramo.huecoMaximoDeLaSenal)")
    }

    @Test("Peso muerto real: el punto más alto de la cadera está en el salto del final (por eso la cadera no servía)")
    func pesoMuertoElProblemaOriginal() {
        // Es lo que hacía la versión anterior: tomar el punto más alto de la CADERA de todo el video.
        let cadera = extraerSerie(pesoMuerto) { puntoBilateral($0, izquierda: .caderaIzquierda, derecha: .caderaDerecha) }
        let indice = indiceDelExtremo(cadera, buscarMinimo: false)!

        #expect(cadera[indice].timestamp > 13.5, "El punto más alto de la cadera cae al final del video: \(cadera[indice].timestamp) s")
    }

    // MARK: - Press de banca

    @Test("Banca real: se pierde de vista la barra durante el levantamiento y el hueco lo delata")
    func bancaSenalInterrumpida() throws {
        let tramo = try segmentar(.pressBanca, secuencia: banca).get()

        // La barra no tiene mediciones durante más de un segundo, justo en la bajada y el contacto.
        #expect(tramo.huecoMaximoDeLaSenal > ParametrosDeSegmentacion.porDefecto.huecoMaximoAceptable * 2,
                "hueco = \(tramo.huecoMaximoDeLaSenal)")
    }

    @Test("Banca real: las caderas casi no se mueven, así que los glúteos NO se despegan")
    func bancaGluteosApoyados() throws {
        let tramo = try segmentar(.pressBanca, secuencia: banca).get()
        let enElTramo = recortar(banca, a: tramo)

        let subida = try #require(medirSubidaDeLaCadera(enElTramo))

        // La versión anterior medía el desplazamiento contra un solo cuadro y en cualquier dirección: daba 0.12 (violación).
        #expect(subida < 0.05, "subida = \(subida)")
        #expect(verificarGluteosEnBanco(enElTramo) == nil)
    }
}

/// El caso de uso completo con esos mismos datos reales.
@MainActor
@Suite("Análisis de peso muerto y banca reales", .serialized)
struct AnalisisDePesoMuertoYBancaRealesTests {

    let context: NSManagedObjectContext
    let atleta: Atleta
    let carpeta: URL
    let videoService: VideoService

    init() throws {
        context = PersistenceController(inMemory: true).container.viewContext
        carpeta = FileManager.default.temporaryDirectory.appending(path: "RealesTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        videoService = VideoService(context: context, directorio: carpeta.appending(path: "Videos"), medidor: MedidorDePrueba())

        atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "reales@test.com"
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

    @Test("Banca real: se rechaza con un mensaje que explica qué hacer, y no se guarda nada")
    func bancaSeRechaza() async throws {
        let video = try await videoImportado()
        let extraccion = DatosRealesCompletos.extraccion(DatosRealesCompletos.bancaConElBrazoTapado, cuadrosAnalizados: DatosRealesCompletos.cuadrosAnalizadosBanca)
        let analizador = AnalizarVideoService(context: context, videoService: videoService, extractor: ExtractorFalso(extraccion: extraccion))

        await #expect(throws: ErrorDeAnalisis.senalInterrumpida(.pressBanca)) {
            try await analizador.analizar(video, tipo: .pressBanca)
        }
        #expect(video.intento == nil)
        let mensaje = ErrorDeAnalisis.senalInterrumpida(.pressBanca).errorDescription ?? ""
        #expect(mensaje.contains("medio segundo") && mensaje.contains("barra"))
    }

    @Test("Peso muerto real: se analiza y se guarda el tramo del levantamiento")
    func pesoMuertoSeAnaliza() async throws {
        let video = try await videoImportado()
        let extraccion = DatosRealesCompletos.extraccion(DatosRealesCompletos.pesoMuertoDeFrente)
        let analizador = AnalizarVideoService(context: context, videoService: videoService, extractor: ExtractorFalso(extraccion: extraccion))

        let resultado = try await analizador.analizar(video, tipo: .pesoMuerto)

        #expect(resultado.segmento.inicio > 2.0 && resultado.segmento.fin < 12.6)
        let intento = try #require(video.intento)
        #expect(intento.inicioSegundos == resultado.segmento.inicio)
        #expect(intento.finSegundos == resultado.segmento.fin)
    }

    @Test("Un hueco largo en la cadera también rechaza una sentadilla")
    func sentadillaConHueco() async throws {
        let video = try await videoImportado()
        // La sentadilla real, quitando un segundo de mediciones justo en la bajada.
        let filas = DatosReales.sentadillaValida.filter { $0[0] < 1.0 || $0[0] > 2.0 }
        let analizador = AnalizarVideoService(context: context, videoService: videoService, extractor: ExtractorFalso(extraccion: DatosReales.extraccion(filas)))

        await #expect(throws: ErrorDeAnalisis.senalInterrumpida(.sentadilla)) {
            try await analizador.analizar(video, tipo: .sentadilla)
        }
        #expect(ErrorDeAnalisis.senalInterrumpida(.sentadilla).errorDescription?.contains("cadera") == true)
    }
}
