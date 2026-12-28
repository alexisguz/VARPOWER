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

protocol MedidorDeVideo {
    func duracion(de url: URL) async -> Double?
}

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

struct VideoService {
    let context: NSManagedObjectContext
    let directorio: URL
    let medidor: any MedidorDeVideo
    let guardarContexto: (NSManagedObjectContext) throws -> Void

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

    static var directorioPorDefecto: URL {
        URL.applicationSupportDirectory.appending(path: "Videos", directoryHint: .isDirectory)
    }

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
            context.delete(video)
            try? FileManager.default.removeItem(at: destino)
            throw VideoError.noSePudoGuardar
        }
        return video
    }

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

    func urlDelArchivo(de video: Video) -> URL {
        directorio.appending(path: video.urlLocal)
    }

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
