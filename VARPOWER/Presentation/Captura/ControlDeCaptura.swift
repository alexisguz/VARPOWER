import Foundation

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

    mutating func volverAListo() {
        fase = .listo
    }

    var estaGrabando: Bool { fase == .grabando }

    static func formatear(_ segundos: TimeInterval) -> String {
        let total = max(0, Int(segundos))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
