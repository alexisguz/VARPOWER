import AVFoundation
import Foundation

nonisolated struct CuadrosDelVideo: Equatable, Sendable {
    static let recomendados = 60.0
    static let minimosParaMedir = 50.0

    let porSegundo: Double

    var redondeados: Int { Int(porSegundo.rounded()) }
    var esSuficiente: Bool { porSegundo >= Self.minimosParaMedir }

    var titulo: String { "Este video está a \(redondeados) fps" }

    var detalle: String {
        esSuficiente
            ? "Ideal para medir la velocidad de la barra."
            : "Para medir mejor la velocidad de la barra, se recomienda usar videos de 60 fps."
    }
}

nonisolated enum LectorDeCuadros {
    static func cuadros(de url: URL) async -> CuadrosDelVideo? {
        let asset = AVURLAsset(url: url)
        guard let pista = try? await asset.loadTracks(withMediaType: .video).first,
              let fps = try? await pista.load(.nominalFrameRate), fps > 0 else { return nil }
        return CuadrosDelVideo(porSegundo: Double(fps))
    }
}
