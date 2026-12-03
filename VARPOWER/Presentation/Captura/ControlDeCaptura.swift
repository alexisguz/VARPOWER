import Foundation

/// Lo que pasa al tocar el botón de grabar. Sin cámara ni SwiftUI, para poder probarlo:
/// quien lo usa hace lo que pide cada `Orden`.
nonisolated struct ControlDeCaptura: Equatable {
    enum Fase: Equatable {
        case listo
        case grabando
    }

    enum Orden: Equatable {
        case empezarAGrabar
        case detener
    }

    private(set) var fase: Fase = .listo

    /// El botón grande: arranca la grabación o la detiene.
    mutating func tocarBoton() -> Orden {
        switch fase {
        case .listo:
            fase = .grabando
            return .empezarAGrabar
        case .grabando:
            fase = .listo
            return .detener
        }
    }

    /// La grabación terminó sola (se llenó el almacenamiento, se interrumpió...) o se cerró la pantalla.
    mutating func volverAListo() {
        fase = .listo
    }

    var estaGrabando: Bool { fase == .grabando }

    /// "0:08", "1:05". Sin límite de duración, así que puede pasar de la hora ("61:05").
    static func formatear(_ segundos: TimeInterval) -> String {
        let total = max(0, Int(segundos))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
