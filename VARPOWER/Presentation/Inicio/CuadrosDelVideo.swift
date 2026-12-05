import AVFoundation
import Foundation

/// Cuántos cuadros por segundo tiene un video, y qué conviene decirle al atleta al respecto.
///
/// La velocidad de la barra se mide siguiendo el disco cuadro a cuadro: con 60 fps hay el doble de puntos que con 30
/// y la velocidad pico (y el momento exacto del despegue) salen más fieles. Con menos igual se puede analizar,
/// solo que con menos detalle.
nonisolated struct CuadrosDelVideo: Equatable, Sendable {
    /// Los que se recomiendan para analizar.
    static let recomendados = 60.0
    /// Desde cuántos se da por bueno (algunos videos "de 60" traen 59,94).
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

/// Lee los cuadros por segundo de un archivo de video.
nonisolated enum LectorDeCuadros {
    /// nil si no se puede leer el video o no informa su frecuencia.
    static func cuadros(de url: URL) async -> CuadrosDelVideo? {
        let asset = AVURLAsset(url: url)
        guard let pista = try? await asset.loadTracks(withMediaType: .video).first,
              let fps = try? await pista.load(.nominalFrameRate), fps > 0 else { return nil }
        return CuadrosDelVideo(porSegundo: Double(fps))
    }
}
