import AVFoundation
import CoreData
import Foundation

enum VideoError: LocalizedError {
    case archivoNoEncontrado
    case videoInvalido
    case noSePudoGuardar

    var errorDescription: String? {
        switch self {
        case .archivoNoEncontrado:
            return "No se encontró el archivo de video."
        case .videoInvalido:
            return "El archivo no es un video válido o está vacío."
        case .noSePudoGuardar:
            return "No se pudo guardar el video en el dispositivo."
        }
    }
}

/// Mide la duración de un video. Es un protocolo (y no una closure) para poder reemplazarlo en los tests
/// sin depender de AVFoundation. Guardar una closure `async` como propiedad hacía que el compilador
/// pasara una URL corrupta a AVFoundation (segfault) con la configuración de concurrencia del proyecto.
protocol MedidorDeVideo {
    /// Duración en segundos, o nil si el archivo no es un video reproducible.
    func duracion(de url: URL) async -> Double?
}

/// Implementación real, con AVFoundation: exige que sea reproducible, tenga pista de video y dure > 0.
struct MedidorAVFoundation: MedidorDeVideo {
    func duracion(de url: URL) async -> Double? {
        let asset = AVURLAsset(url: url)
        do {
            let reproducible = try await asset.load(.isPlayable)
            let pistasDeVideo = try await asset.loadTracks(withMediaType: .video)
            let duracion = try await asset.load(.duration).seconds
            guard reproducible, !pistasDeVideo.isEmpty, duracion.isFinite, duracion > 0 else { return nil }
            return duracion
        } catch {
            return nil
        }
    }
}

/// Importa videos al almacenamiento privado de la app y los registra en Core Data.
///
/// Decisiones de diseño:
/// - En `Video.urlLocal` se guarda solo el NOMBRE del archivo, no la ruta completa: en iOS la
///   ruta del contenedor de la app puede cambiar entre actualizaciones/reinstalaciones, y una ruta
///   absoluta guardada quedaría rota. La ruta real se resuelve con `urlDelArchivo(de:)`.
/// - Los archivos se guardan con `FileProtectionType.complete` (misma política que la base de
///   datos) y excluidos del backup de iCloud (un video puede pesar cientos de MB).
struct VideoService {
    let context: NSManagedObjectContext
    let directorio: URL
    /// Mide la duración (y valida que sea un video). Inyectable para testear sin AVFoundation.
    let medidor: any MedidorDeVideo
    /// Persiste el contexto. Es inyectable para poder simular un fallo de guardado en los tests.
    let guardarContexto: (NSManagedObjectContext) throws -> Void

    /// Con los valores por defecto guarda en `directorioPorDefecto` y mide con AVFoundation.
    /// (Los defaults se resuelven acá adentro y no en la firma: poner `VideoService.xxx` como valor por
    /// defecto del parámetro hace caer el compilador de Swift con el aislamiento MainActor del proyecto.)
    init(
        context: NSManagedObjectContext,
        directorio: URL? = nil,
        medidor: (any MedidorDeVideo)? = nil,
        guardarContexto: ((NSManagedObjectContext) throws -> Void)? = nil
    ) {
        self.context = context
        self.directorio = directorio ?? Self.directorioPorDefecto
        self.medidor = medidor ?? MedidorAVFoundation()
        self.guardarContexto = guardarContexto ?? { try $0.save() }
    }

    /// Application Support/Videos (no visible para el usuario en la app Archivos).
    static var directorioPorDefecto: URL {
        URL.applicationSupportDirectory.appending(path: "Videos", directoryHint: .isDirectory)
    }

    // MARK: - Importar

    /// Valida el archivo, lo guarda en el almacenamiento de la app y crea la entidad `Video`.
    ///
    /// - Parameters:
    ///   - origen: Archivo de video a importar (por ejemplo, el que entrega el selector de fotos).
    ///   - atleta: Dueño del video.
    ///   - moverArchivo: `true` si `origen` es un archivo temporal propio, que se mueve en vez de
    ///     copiarse (evita duplicar videos grandes en disco). `false` copia y deja el original.
    @discardableResult
    func importarVideo(desde origen: URL, de atleta: Atleta, pesoKg: Double? = nil, moverArchivo: Bool = false) async throws -> Video {
        guard FileManager.default.fileExists(atPath: origen.path) else {
            throw VideoError.archivoNoEncontrado
        }
        guard let duracion = await medidor.duracion(de: origen) else {
            throw VideoError.videoInvalido
        }

        let id = UUID()
        let extensionArchivo = origen.pathExtension.isEmpty ? "mov" : origen.pathExtension.lowercased()
        let nombre = "\(id.uuidString).\(extensionArchivo)"
        let destino = directorio.appending(path: nombre)

        do {
            try await Self.guardarArchivo(de: origen, en: destino, mover: moverArchivo)
        } catch {
            throw VideoError.noSePudoGuardar
        }

        let video = Video(entity: NSEntityDescription.entity(forEntityName: "Video", in: context)!, insertInto: context)
        video.id = id
        video.fechaCaptura = Date()
        video.urlLocal = nombre
        video.duracionSegundos = duracion
        video.estaAnalizado = false
        video.pesoEnKilos = pesoKg
        video.atleta = atleta

        do {
            try guardarContexto(context)
        } catch {
            // Sin registro en la base el archivo quedaría huérfano: se deshace todo.
            context.delete(video)
            try? FileManager.default.removeItem(at: destino)
            throw VideoError.noSePudoGuardar
        }
        return video
    }

    /// Copia/mueve el archivo fuera del hilo principal (un video puede ser muy pesado).
    @concurrent
    private static func guardarArchivo(de origen: URL, en destino: URL, mover: Bool) async throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: destino.deletingLastPathComponent(), withIntermediateDirectories: true)
        if mover {
            try fileManager.moveItem(at: origen, to: destino)
        } else {
            try fileManager.copyItem(at: origen, to: destino)
        }

        var recursos = URLResourceValues()
        recursos.isExcludedFromBackup = true
        var archivo = destino
        try archivo.setResourceValues(recursos)
        try? fileManager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: destino.path)
    }

    // MARK: - Consultar y eliminar

    /// Ruta actual del archivo de un video guardado.
    func urlDelArchivo(de video: Video) -> URL {
        directorio.appending(path: video.urlLocal)
    }

    /// Corrige los kilos de un video ya guardado. Si no se puede guardar, el video conserva el peso anterior.
    func actualizarPeso(de video: Video, a pesoKg: Double) throws {
        let anterior = video.pesoEnKilos
        video.pesoEnKilos = pesoKg
        do {
            try context.save()
        } catch {
            video.pesoEnKilos = anterior
            throw error
        }
    }

    /// Borra el archivo del disco, los archivos asociados (como las posiciones guardadas `<id>.poses.json`)
    /// y el registro (con su intento y violaciones, en cascada).
    func eliminarVideo(_ video: Video) throws {
        let prefijo = video.id.uuidString
        let archivos = ((try? FileManager.default.contentsOfDirectory(atPath: directorio.path)) ?? [])
            .filter { $0.hasPrefix(prefijo) }
            .map { directorio.appending(path: $0) }
        context.delete(video)
        try context.save()
        for archivo in archivos { try? FileManager.default.removeItem(at: archivo) }
    }
}
