import CoreGraphics
import Foundation

struct GeometriaDelGrafico {
    let duracion: TimeInterval
    let rangoDeAltura: ClosedRange<Double>
    let tamaño: CGSize

    var margenVertical: CGFloat = 14
    var inicio: TimeInterval = 0

    func x(paraTiempo tiempo: TimeInterval) -> CGFloat {
        guard duracion > 0 else { return 0 }
        return CGFloat(min(max((tiempo - inicio) / duracion, 0), 1)) * tamaño.width
    }

    func tiempo(paraX x: CGFloat) -> TimeInterval {
        guard tamaño.width > 0 else { return inicio }
        return inicio + Double(min(max(x / tamaño.width, 0), 1)) * duracion
    }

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
