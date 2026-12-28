import CoreGraphics
import Foundation

nonisolated struct SeleccionDeRecorte: Equatable {
    enum Manija: Equatable {
        case inicio
        case fin
    }

    static let duracionMinima: TimeInterval = 2
    static let tolerancia: TimeInterval = 0.05

    let duracion: TimeInterval
    private(set) var inicio: TimeInterval
    private(set) var fin: TimeInterval

    init(duracion: TimeInterval, rango: ClosedRange<TimeInterval>? = nil) {
        self.duracion = max(duracion, 0)
        inicio = 0
        fin = self.duracion
        guard let rango else { return }
        let desde = max(rango.lowerBound, 0)
        let hasta = min(rango.upperBound, self.duracion)
        guard hasta - desde >= minimo - 0.001 else { return }
        inicio = desde
        fin = hasta
    }

    private var minimo: TimeInterval { min(Self.duracionMinima, duracion) }

    var duracionElegida: TimeInterval { fin - inicio }

    var esElVideoEntero: Bool { inicio <= Self.tolerancia && fin >= duracion - Self.tolerancia }

    var rango: ClosedRange<TimeInterval>? { esElVideoEntero ? nil : inicio...fin }

    func tiempo(de manija: Manija) -> TimeInterval {
        manija == .inicio ? inicio : fin
    }

    mutating func mover(_ manija: Manija, a tiempo: TimeInterval) {
        switch manija {
        case .inicio: inicio = min(max(tiempo, 0), fin - minimo)
        case .fin: fin = max(min(tiempo, duracion), inicio + minimo)
        }
    }

    mutating func usarElVideoEntero() {
        inicio = 0
        fin = duracion
    }

    func manijaCercana(a tiempo: TimeInterval) -> Manija {
        tiempo < (inicio + fin) / 2 ? .inicio : .fin
    }

    func posicion(de tiempo: TimeInterval, ancho: CGFloat) -> CGFloat {
        guard duracion > 0 else { return 0 }
        return CGFloat(min(max(tiempo / duracion, 0), 1)) * ancho
    }

    func tiempo(enLaPosicion x: CGFloat, ancho: CGFloat) -> TimeInterval {
        guard ancho > 0 else { return 0 }
        return Double(min(max(x / ancho, 0), 1)) * duracion
    }

    static func formatear(_ segundos: TimeInterval) -> String {
        let decimas = Int((max(segundos, 0) * 10).rounded())
        return String(format: "%d:%02d.%d", decimas / 600, decimas / 10 % 60, decimas % 10)
    }
}
