import AVFoundation
import CoreData
import Foundation
import Testing
@testable import VARPOWER

/// Tests de VideoService: importar videos al almacenamiento de la app y registrarlos en Core Data.
// Mismo motivo que CoreDataModelTests: viewContext en el hilo principal, de a un test a la vez.
@MainActor
@Suite("Tests de VideoService", .serialized)
struct VideoServiceTests {

    let context: NSManagedObjectContext
    let atleta: Atleta
    let carpetaDeTrabajo: URL   // aislada por test: origen de los archivos y destino de los videos
    let directorioDeVideos: URL

    init() throws {
        context = PersistenceController(inMemory: true).container.viewContext
        carpetaDeTrabajo = FileManager.default.temporaryDirectory.appending(path: "VideoServiceTests-\(UUID().uuidString)")
        directorioDeVideos = carpetaDeTrabajo.appending(path: "Videos")
        try FileManager.default.createDirectory(at: carpetaDeTrabajo, withIntermediateDirectories: true)

        atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "video@test.com"
        atleta.passwordHash = "hash"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 80
        try context.save()
    }

    // MARK: - Ayudas

    /// Medidor falso: devuelve siempre la misma duración (nil = "no es un video").
    private struct MedidorFijo: MedidorDeVideo {
        let valor: Double?
        func duracion(de url: URL) async -> Double? { valor }
    }

    /// Servicio con una duración inyectada, para no depender de AVFoundation.
    private func servicio(duracion: Double?) -> VideoService {
        VideoService(context: context, directorio: directorioDeVideos, medidor: MedidorFijo(valor: duracion))
    }

    private func archivoFalso(nombre: String = "falso.mov", contenido: String = "no es un video de verdad") throws -> URL {
        let url = carpetaDeTrabajo.appending(path: nombre)
        try Data(contenido.utf8).write(to: url)
        return url
    }

    /// Video real de 1 segundo (negro, 64x64, 10 fps) generado con AVAssetWriter.
    private func crearVideoReal(segundos: Int = 1) async throws -> URL {
        let url = carpetaDeTrabajo.appending(path: "real-\(UUID().uuidString).mov")
        let escritor = try AVAssetWriter(outputURL: url, fileType: .mov)
        let entrada = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64
        ])
        let adaptador = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: entrada, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64
        ])
        escritor.add(entrada)
        escritor.startWriting()
        escritor.startSession(atSourceTime: .zero)

        let fps = 10
        for i in 0..<(segundos * fps) {
            while !entrada.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32BGRA, nil, &buffer)
            adaptador.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps)))
        }
        entrada.markAsFinished()
        await escritor.finishWriting()
        try #require(escritor.status == .completed, "No se pudo generar el video de prueba")
        return url
    }

    // MARK: - Importar

    @Test("Importar copia el archivo, crea el Video y deja el original")
    func importarCopiaYRegistra() async throws {
        let origen = try archivoFalso(nombre: "levantamiento.MOV")

        let video = try await servicio(duracion: 7.5).importarVideo(desde: origen, de: atleta)

        #expect(video.atleta == atleta)
        #expect(video.duracionSegundos == 7.5)
        #expect(video.estaAnalizado == false)
        #expect(video.urlLocal == "\(video.id.uuidString).mov")   // solo el nombre, extensión en minúscula
        #expect(!video.urlLocal.contains("/"))
        #expect(FileManager.default.fileExists(atPath: directorioDeVideos.appending(path: video.urlLocal).path))
        #expect(FileManager.default.fileExists(atPath: origen.path), "Copiar no debe borrar el original")
        #expect(try context.count(for: Video.fetchRequest()) == 1)
    }

    @Test("El peso que se intentó levantar queda guardado en el video; sin dato queda vacío")
    func importarGuardaElPeso() async throws {
        let conPeso = try await servicio(duracion: 8).importarVideo(desde: archivoFalso(nombre: "con.mov"), de: atleta, pesoKg: 62.5)
        let sinPeso = try await servicio(duracion: 8).importarVideo(desde: archivoFalso(nombre: "sin.mov"), de: atleta)
        #expect(conPeso.pesoEnKilos == 62.5)
        #expect(sinPeso.pesoEnKilos == nil)
    }

    @Test("Corregir el peso de un video guardado: lo cambia y también sirve si no tenía peso")
    func actualizarElPeso() async throws {
        let video = try await servicio(duracion: 8).importarVideo(desde: archivoFalso(nombre: "a.mov"), de: atleta, pesoKg: 80)
        let sinPeso = try await servicio(duracion: 8).importarVideo(desde: archivoFalso(nombre: "b.mov"), de: atleta)
        try servicio(duracion: 8).actualizarPeso(de: video, a: 82.5)
        try servicio(duracion: 8).actualizarPeso(de: sinPeso, a: 100)
        #expect(video.pesoEnKilos == 82.5)
        #expect(sinPeso.pesoEnKilos == 100)
        #expect(!context.hasChanges)
    }

    @Test("Importar con mover quita el archivo de origen")
    func importarMoviendo() async throws {
        let origen = try archivoFalso()

        let video = try await servicio(duracion: 3).importarVideo(desde: origen, de: atleta, moverArchivo: true)

        #expect(!FileManager.default.fileExists(atPath: origen.path))
        #expect(FileManager.default.fileExists(atPath: directorioDeVideos.appending(path: video.urlLocal).path))
    }

    @Test("Un archivo inexistente se rechaza sin crear nada")
    func archivoInexistente() async throws {
        let fantasma = carpetaDeTrabajo.appending(path: "no-existe.mov")

        await #expect(throws: VideoError.archivoNoEncontrado) {
            try await servicio(duracion: 5).importarVideo(desde: fantasma, de: atleta)
        }
        #expect(try context.count(for: Video.fetchRequest()) == 0)
    }

    @Test("Un archivo que no es video se rechaza sin crear registro ni copia")
    func noEsVideo() async throws {
        let origen = try archivoFalso()

        await #expect(throws: VideoError.videoInvalido) {
            try await servicio(duracion: nil).importarVideo(desde: origen, de: atleta)
        }
        #expect(try context.count(for: Video.fetchRequest()) == 0)
        let copiados = (try? FileManager.default.contentsOfDirectory(atPath: directorioDeVideos.path)) ?? []
        #expect(copiados.isEmpty)
    }

    @Test("Si falla el guardado en la base, no queda el archivo huérfano ni el registro")
    func fallaElGuardadoYSeLimpia() async throws {
        struct FalloDeDisco: Error {}
        let origen = try archivoFalso()
        let servicioQueFalla = VideoService(
            context: context,
            directorio: directorioDeVideos,
            medidor: MedidorFijo(valor: 4),
            guardarContexto: { _ in throw FalloDeDisco() }
        )

        await #expect(throws: VideoError.noSePudoGuardar) {
            try await servicioQueFalla.importarVideo(desde: origen, de: atleta)
        }

        let copiados = (try? FileManager.default.contentsOfDirectory(atPath: directorioDeVideos.path)) ?? []
        #expect(copiados.isEmpty, "El archivo copiado debe borrarse si no se pudo registrar")
        #expect(try context.count(for: Video.fetchRequest()) == 0, "El Video no guardado debe descartarse")
    }

    // MARK: - Eliminar y resolver ruta

    @Test("urlDelArchivo resuelve contra el directorio actual")
    func resuelveLaRuta() async throws {
        let servicio = servicio(duracion: 2)
        let video = try await servicio.importarVideo(desde: try archivoFalso(), de: atleta)

        #expect(servicio.urlDelArchivo(de: video) == directorioDeVideos.appending(path: video.urlLocal))
    }

    @Test("Eliminar borra el archivo y el registro")
    func eliminarBorraTodo() async throws {
        let servicio = servicio(duracion: 2)
        let video = try await servicio.importarVideo(desde: try archivoFalso(), de: atleta)
        let archivo = servicio.urlDelArchivo(de: video)

        try servicio.eliminarVideo(video)

        #expect(!FileManager.default.fileExists(atPath: archivo.path))
        #expect(try context.count(for: Video.fetchRequest()) == 0)
    }

    // MARK: - AVFoundation real

    @Test("Con un video real, mide la duración con AVFoundation")
    func duracionDeUnVideoReal() async throws {
        let video = try await crearVideoReal(segundos: 1)

        let duracion = try #require(await MedidorAVFoundation().duracion(de: video))

        #expect(abs(duracion - 1.0) < 0.2)
    }

    @Test("Un archivo de texto con extensión .mov no pasa la validación de AVFoundation")
    func textoDisfrazadoDeVideo() async throws {
        let impostor = try archivoFalso(nombre: "impostor.mov")

        #expect(await MedidorAVFoundation().duracion(de: impostor) == nil)
    }

    @Test("Importación completa con un video real")
    func importarVideoReal() async throws {
        let origen = try await crearVideoReal(segundos: 1)
        let servicio = VideoService(context: context, directorio: directorioDeVideos)

        let video = try await servicio.importarVideo(desde: origen, de: atleta)

        #expect(abs(video.duracionSegundos - 1.0) < 0.2)
        #expect(FileManager.default.fileExists(atPath: servicio.urlDelArchivo(de: video).path))
    }
}
