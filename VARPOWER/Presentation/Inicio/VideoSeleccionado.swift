import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Video elegido en el selector de fotos, ya copiado a un archivo temporal propio de la app
/// (el archivo que entrega el selector se borra al terminar la carga).
struct VideoSeleccionado: Transferable {
    let url: URL

    nonisolated static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { recibido in
            let extensionArchivo = recibido.file.pathExtension.isEmpty ? "mov" : recibido.file.pathExtension
            let destino = FileManager.default.temporaryDirectory
                .appending(path: "\(UUID().uuidString).\(extensionArchivo)")
            try FileManager.default.copyItem(at: recibido.file, to: destino)
            return VideoSeleccionado(url: destino)
        }
    }
}

/// El video elegido de la galería o recién grabado, a la espera de que el atleta cargue los datos del levantamiento.
struct ElegidoParaAnalizar: Identifiable {
    let id = UUID()
    let url: URL
}

/// El video y el levantamiento elegidos, mientras se recorta (y en banca se marca) antes de analizar.
struct AnalisisPorPreparar: Identifiable {
    let id = UUID()
    let video: Video
    let tipo: TipoLevantamiento
}
