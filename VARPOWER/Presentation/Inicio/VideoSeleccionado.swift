import Foundation
import SwiftUI
import UniformTypeIdentifiers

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

struct ElegidoParaAnalizar: Identifiable {
    let id = UUID()
    let url: URL
}

struct AnalisisPorPreparar: Identifiable {
    let id = UUID()
    let video: Video
    let tipo: TipoLevantamiento
}
