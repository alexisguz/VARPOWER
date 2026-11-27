import CoreGraphics
import Foundation

/// Traduce entre tiempo/altura y posiciones del gráfico de la curva. Lógica pura para poder probarla.
struct GeometriaDelGrafico {
    let duracion: TimeInterval
    let rangoDeAltura: ClosedRange<Double>
    let tamaño: CGSize

    /// Márgenes internos para que el trazo no quede pegado al borde.
    var margenVertical: CGFloat = 14

    func x(paraTiempo tiempo: TimeInterval) -> CGFloat {
        guard duracion > 0 else { return 0 }
        return CGFloat(min(max(tiempo / duracion, 0), 1)) * tamaño.width
    }

    /// Tiempo correspondiente a una posición horizontal. Siempre queda dentro del video, aunque el dedo se salga del gráfico.
    func tiempo(paraX x: CGFloat) -> TimeInterval {
        guard tamaño.width > 0 else { return 0 }
        return Double(min(max(x / tamaño.width, 0), 1)) * duracion
    }

    /// La altura MÁS ALTA queda ARRIBA del gráfico.
    func y(paraAltura altura: Double) -> CGFloat {
        let ancho = rangoDeAltura.upperBound - rangoDeAltura.lowerBound
        guard ancho > 0 else { return tamaño.height / 2 }
        let fraccion = CGFloat((altura - rangoDeAltura.lowerBound) / ancho)
        let util = tamaño.height - 2 * margenVertical
        return margenVertical + (1 - min(max(fraccion, 0), 1)) * util
    }

    func punto(_ muestra: MuestraDeAltura) -> CGPoint {
        CGPoint(x: x(paraTiempo: muestra.timestamp), y: y(paraAltura: muestra.altura))
    }
}
