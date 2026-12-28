import CoreGraphics
import Foundation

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
            return "Tocá el centro del disco más cercano a la cámara y arrastrá hasta su borde, para encerrarlo en un círculo. Su tamaño (45 cm) se usa como medida."
        case .discoLejano:
            return "Encerrá la parte que se ve del disco del otro lado, sin incluir el disco cercano."
        case .cadera:
            return "Dibujá un recuadro chico sobre el short, en su borde de arriba y a la altura de la cadera. Evitá incluir el rack."
        }
    }

    var esCircular: Bool { self == .discoCercano }

    var sePuedeOmitir: Bool { self != .discoCercano }
}

struct MarcadoDeBanca: Equatable {
    let pasos: [PasoDeMarcado]
    let discoOmitible: Bool
    private(set) var paso: PasoDeMarcado?
    private(set) var cajas: [PasoDeMarcado: CGRect] = [:]

    static let ladoMinimo = 0.02

    init(pasos: [PasoDeMarcado] = PasoDeMarcado.allCases, discoOmitible: Bool = false) {
        self.pasos = pasos
        self.discoOmitible = discoOmitible
        self.paso = pasos.first
    }

    static func para(_ tipo: TipoLevantamiento) -> MarcadoDeBanca {
        tipo == .pressBanca ? MarcadoDeBanca() : MarcadoDeBanca(pasos: [.discoCercano], discoOmitible: true)
    }

    var terminado: Bool { paso == nil }
    var empezado: Bool { paso != pasos.first }

    var numeroDelPaso: Int? { paso.flatMap { pasos.firstIndex(of: $0) }.map { $0 + 1 } }

    var puedeOmitir: Bool {
        guard let paso else { return false }
        return paso == .discoCercano ? discoOmitible : paso.sePuedeOmitir
    }

    var sinDisco: Bool { terminado && cajas[.discoCercano] == nil }

    @discardableResult
    mutating func marcar(_ caja: CGRect) -> Bool {
        guard let actual = paso, caja.width >= Self.ladoMinimo, caja.height >= Self.ladoMinimo else { return false }
        cajas[actual] = caja
        avanzar()
        return true
    }

    mutating func omitir() {
        guard puedeOmitir else { return }
        avanzar()
    }

    mutating func reiniciar() {
        self = MarcadoDeBanca(pasos: pasos, discoOmitible: discoOmitible)
    }

    func marcas(enElSegundo tiempo: TimeInterval) -> MarcasDeBanca? {
        guard terminado, let cercano = cajas[.discoCercano] else { return nil }
        return MarcasDeBanca(tiempo: tiempo, discoCercano: cercano, discoLejano: cajas[.discoLejano], cadera: cajas[.cadera])
    }

    private mutating func avanzar() {
        guard let actual = paso, let indice = pasos.firstIndex(of: actual) else { return }
        paso = pasos.indices.contains(indice + 1) ? pasos[indice + 1] : nil
    }
}

enum GeometriaDeMarcado {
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

    static func cajaCircular(centro: CGPoint, borde: CGPoint, en video: CGRect) -> CGRect {
        guard video.width > 0, video.height > 0 else { return .zero }
        let cx = min(max(centro.x, video.minX), video.maxX)
        let cy = min(max(centro.y, video.minY), video.maxY)
        let hastaElBorde = Double(((borde.x - cx) * (borde.x - cx) + (borde.y - cy) * (borde.y - cy)).squareRoot())
        let cabe = min(cx - video.minX, video.maxX - cx, cy - video.minY, video.maxY - cy)
        let radio = min(hastaElBorde, Double(cabe))
        let ancho = 2 * radio / video.width
        let alto = 2 * radio / video.height
        let x = (cx - video.minX) / video.width
        let y = 1 - (cy - video.minY) / video.height
        return CGRect(x: x - ancho / 2, y: y - alto / 2, width: ancho, height: alto)
    }

    static func rectangulo(_ caja: CGRect, en video: CGRect) -> CGRect {
        CGRect(
            x: video.minX + caja.minX * video.width,
            y: video.minY + (1 - caja.maxY) * video.height,
            width: caja.width * video.width,
            height: caja.height * video.height
        )
    }
}
