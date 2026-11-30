import CoreGraphics
import Foundation

/// El tramo del video que el atleta elige analizar. Es un tipo puro para poder probarlo sin pantalla.
nonisolated struct SeleccionDeRecorte: Equatable {
    enum Manija: Equatable {
        case inicio
        case fin
    }

    /// Tramo mínimo, en segundos: menos que esto no alcanza para un levantamiento.
    static let duracionMinima: TimeInterval = 2
    /// A menos de esta distancia de un borde del video se considera que no se recortó de ese lado.
    static let tolerancia: TimeInterval = 0.05

    let duracion: TimeInterval
    private(set) var inicio: TimeInterval
    private(set) var fin: TimeInterval

    /// - Parameter rango: El tramo elegido antes. Si es nil, o ya no entra en el video, se empieza con el video entero.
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

    /// En un video más corto que el mínimo no hay nada que recortar: las manijas quedan en los bordes.
    private var minimo: TimeInterval { min(Self.duracionMinima, duracion) }

    var duracionElegida: TimeInterval { fin - inicio }

    var esElVideoEntero: Bool { inicio <= Self.tolerancia && fin >= duracion - Self.tolerancia }

    /// El rango que se le pasa al análisis. nil = todo el video.
    var rango: ClosedRange<TimeInterval>? { esElVideoEntero ? nil : inicio...fin }

    func tiempo(de manija: Manija) -> TimeInterval {
        manija == .inicio ? inicio : fin
    }

    /// Mueve una manija sin salirse del video ni dejar un tramo más corto que el mínimo.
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

    /// La manija que agarra un dedo apoyado en ese instante: la más cercana. Se decide al empezar a arrastrar,
    /// porque en un video largo las dos pueden quedar casi pegadas.
    func manijaCercana(a tiempo: TimeInterval) -> Manija {
        tiempo < (inicio + fin) / 2 ? .inicio : .fin
    }

    // MARK: - Pantalla

    /// Posición horizontal de un instante en una barra de ese ancho.
    func posicion(de tiempo: TimeInterval, ancho: CGFloat) -> CGFloat {
        guard duracion > 0 else { return 0 }
        return CGFloat(min(max(tiempo / duracion, 0), 1)) * ancho
    }

    /// El instante que corresponde a una posición horizontal de la barra.
    func tiempo(enLaPosicion x: CGFloat, ancho: CGFloat) -> TimeInterval {
        guard ancho > 0 else { return 0 }
        return Double(min(max(x / ancho, 0), 1)) * duracion
    }

    /// "0:03.4"
    static func formatear(_ segundos: TimeInterval) -> String {
        let decimas = Int((max(segundos, 0) * 10).rounded())
        return String(format: "%d:%02d.%d", decimas / 600, decimas / 10 % 60, decimas % 10)
    }
}
