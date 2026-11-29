import CoreGraphics
import Foundation

/// Los tres pasos del marcado de un press de banca, en orden.
enum PasoDeMarcado: Int, CaseIterable {
    case discoCercano
    case discoLejano
    case cadera

    var titulo: String {
        switch self {
        case .discoCercano: return "Disco cercano"
        case .discoLejano: return "Disco del otro lado"
        case .cadera: return "Cadera"
        }
    }

    var instrucciones: String {
        switch self {
        case .discoCercano:
            return "Arrastrá el dedo para encerrar justo el disco más cercano a la cámara, de borde a borde. Su tamaño se usa como medida."
        case .discoLejano:
            return "Encerrá la parte que se ve del disco del otro lado, sin incluir el disco cercano."
        case .cadera:
            return "Dibujá un recuadro chico sobre el short, en su borde de arriba y a la altura de la cadera. Evitá incluir el rack."
        }
    }

    /// El disco cercano es imprescindible. Sin los otros, sus reglas quedan "no evaluables".
    var sePuedeOmitir: Bool { self != .discoCercano }
}

/// Lo que se va marcando. Es un tipo puro para poder probarlo sin pantalla.
struct MarcadoDeBanca: Equatable {
    private(set) var paso: PasoDeMarcado? = .discoCercano
    /// Recuadro de cada paso ya resuelto; un paso omitido no está.
    private(set) var cajas: [PasoDeMarcado: CGRect] = [:]

    /// Lado mínimo de un recuadro, como fracción de la imagen: más chico no se puede seguir (y suele ser un toque).
    static let ladoMinimo = 0.02

    var terminado: Bool { paso == nil }
    var empezado: Bool { paso != .discoCercano }

    /// Guarda el recuadro del paso actual y pasa al siguiente. `false` si el recuadro es demasiado chico.
    @discardableResult
    mutating func marcar(_ caja: CGRect) -> Bool {
        guard let actual = paso, caja.width >= Self.ladoMinimo, caja.height >= Self.ladoMinimo else { return false }
        cajas[actual] = caja
        avanzar()
        return true
    }

    mutating func omitir() {
        guard let actual = paso, actual.sePuedeOmitir else { return }
        avanzar()
    }

    mutating func reiniciar() {
        self = MarcadoDeBanca()
    }

    func marcas(enElSegundo tiempo: TimeInterval) -> MarcasDeBanca? {
        guard terminado, let cercano = cajas[.discoCercano] else { return nil }
        return MarcasDeBanca(tiempo: tiempo, discoCercano: cercano, discoLejano: cajas[.discoLejano], cadera: cajas[.cadera])
    }

    private mutating func avanzar() {
        paso = paso.flatMap { PasoDeMarcado(rawValue: $0.rawValue + 1) }
    }
}

/// Conversiones entre la pantalla (origen arriba a la izquierda) y las coordenadas del análisis
/// (normalizadas, origen abajo a la izquierda).
enum GeometriaDeMarcado {
    /// Recuadro normalizado que encierra el arrastre entre dos puntos de la pantalla.
    /// - Parameter video: El rectángulo que ocupa el video en la vista. Lo que quede fuera se recorta.
    static func caja(desde a: CGPoint, hasta b: CGPoint, en video: CGRect) -> CGRect {
        guard video.width > 0, video.height > 0 else { return .zero }
        func normalizado(_ punto: CGPoint) -> CGPoint {
            CGPoint(
                x: min(max((punto.x - video.minX) / video.width, 0), 1),
                y: 1 - min(max((punto.y - video.minY) / video.height, 0), 1)
            )
        }
        let p = normalizado(a)
        let q = normalizado(b)
        return CGRect(x: min(p.x, q.x), y: min(p.y, q.y), width: abs(p.x - q.x), height: abs(p.y - q.y))
    }

    /// El recuadro de pantalla de una caja normalizada.
    static func rectangulo(_ caja: CGRect, en video: CGRect) -> CGRect {
        CGRect(
            x: video.minX + caja.minX * video.width,
            y: video.minY + (1 - caja.maxY) * video.height,
            width: caja.width * video.width,
            height: caja.height * video.height
        )
    }
}
