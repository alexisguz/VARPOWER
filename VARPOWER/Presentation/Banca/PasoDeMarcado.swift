import CoreGraphics
import Foundation

/// Los pasos del marcado de un video, en orden. El press de banca usa los tres; la sentadilla y el peso muerto,
/// solo el disco cercano (para dibujar el recorrido de la barra y medir su velocidad).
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

    /// El disco cercano se marca como un círculo (es lo que es); lo demás, con un recuadro.
    var esCircular: Bool { self == .discoCercano }

    /// En la banca el disco cercano es imprescindible; los otros pasos se pueden omitir (sus reglas quedan "no evaluables").
    var sePuedeOmitir: Bool { self != .discoCercano }
}

/// Lo que se va marcando. Es un tipo puro para poder probarlo sin pantalla.
struct MarcadoDeBanca: Equatable {
    /// Los pasos que se piden, en orden.
    let pasos: [PasoDeMarcado]
    /// Si se puede omitir el disco cercano. En sentadilla y peso muerto el análisis sale igual sin él (de la pose),
    /// solo que sin recorrido de la barra ni velocidad. En la banca no: todo el análisis depende de él.
    let discoOmitible: Bool
    private(set) var paso: PasoDeMarcado?
    /// Recuadro de cada paso ya resuelto; un paso omitido no está.
    private(set) var cajas: [PasoDeMarcado: CGRect] = [:]

    /// Lado mínimo de un recuadro, como fracción de la imagen: más chico no se puede seguir (y suele ser un toque).
    static let ladoMinimo = 0.02

    init(pasos: [PasoDeMarcado] = PasoDeMarcado.allCases, discoOmitible: Bool = false) {
        self.pasos = pasos
        self.discoOmitible = discoOmitible
        self.paso = pasos.first
    }

    /// El marcado que corresponde a cada levantamiento.
    static func para(_ tipo: TipoLevantamiento) -> MarcadoDeBanca {
        tipo == .pressBanca ? MarcadoDeBanca() : MarcadoDeBanca(pasos: [.discoCercano], discoOmitible: true)
    }

    var terminado: Bool { paso == nil }
    var empezado: Bool { paso != pasos.first }

    /// Cuál es el paso actual (de 1 en adelante) para mostrar "2 de 3".
    var numeroDelPaso: Int? { paso.flatMap { pasos.firstIndex(of: $0) }.map { $0 + 1 } }

    var puedeOmitir: Bool {
        guard let paso else { return false }
        return paso == .discoCercano ? discoOmitible : paso.sePuedeOmitir
    }

    /// Se terminó de marcar sin disco: se analiza sin recorrido ni velocidad.
    var sinDisco: Bool { terminado && cajas[.discoCercano] == nil }

    /// Guarda el recuadro del paso actual y pasa al siguiente. `false` si el recuadro es demasiado chico.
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

    /// nil si falta marcar algo, o si se omitió el disco (que en sentadilla y peso muerto es válido: se analiza sin él).
    func marcas(enElSegundo tiempo: TimeInterval) -> MarcasDeBanca? {
        guard terminado, let cercano = cajas[.discoCercano] else { return nil }
        return MarcasDeBanca(tiempo: tiempo, discoCercano: cercano, discoLejano: cajas[.discoLejano], cadera: cajas[.cadera])
    }

    private mutating func avanzar() {
        guard let actual = paso, let indice = pasos.firstIndex(of: actual) else { return }
        paso = pasos.indices.contains(indice + 1) ? pasos[indice + 1] : nil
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

    /// El recuadro (normalizado) que encierra un círculo: se toca el centro y se arrastra hasta el borde.
    ///
    /// Es un cuadrado EN PÍXELES (el mismo largo en ancho y en alto), que en coordenadas normalizadas es más angosto
    /// que alto o al revés según la proporción del video. Así el alto del recuadro es el diámetro del disco y se
    /// puede usar como medida. Si el círculo se saldría de la imagen, se achica hasta que entre.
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
