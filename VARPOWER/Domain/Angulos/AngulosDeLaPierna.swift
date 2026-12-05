import CoreGraphics
import Foundation

// MARK: - Ángulos de la cadera y la rodilla
//
// Se miden sobre UN solo lado del cuerpo: el que Vision ve mejor (en un video de costado, el más cercano a la cámara).
//
// - Cadera: hombro – cadera – rodilla. De pie, derecho, son 180°; con la espalda inclinada al despegar un peso muerto, mucho menos.
// - Rodilla: cadera – rodilla – tobillo. Con la pierna estirada son 180°.
//
// Las coordenadas de Vision son una fracción del ancho y del alto de la imagen, y esas dos medidas no son iguales:
// un ángulo calculado directamente sobre ellas sale deformado. Por eso se corrige con la proporción del video.

enum LadoDelCuerpo: Equatable {
    case izquierdo, derecho

    var hombro: NombreArticulacion { self == .izquierdo ? .hombroIzquierdo : .hombroDerecho }
    var cadera: NombreArticulacion { self == .izquierdo ? .caderaIzquierda : .caderaDerecha }
    var rodilla: NombreArticulacion { self == .izquierdo ? .rodillaIzquierda : .rodillaDerecha }
    var tobillo: NombreArticulacion { self == .izquierdo ? .tobilloIzquierdo : .tobilloDerecho }
}

struct AngulosDeLaPierna: Equatable {
    /// En grados. nil si en ese cuadro no se detectaron las articulaciones necesarias.
    var cadera: Double?
    var rodilla: Double?
}

/// Los ángulos de todo el video, ya suavizados, para consultar el de cualquier instante.
struct SerieDeAngulos: Equatable {
    let lado: LadoDelCuerpo
    private let tiemposDeCadera: [TimeInterval]
    private let cadera: [Double]
    private let tiemposDeRodilla: [TimeInterval]
    private let rodilla: [Double]

    static let vacia = SerieDeAngulos(lado: .izquierdo, tiemposDeCadera: [], cadera: [], tiemposDeRodilla: [], rodilla: [])

    fileprivate init(lado: LadoDelCuerpo, tiemposDeCadera: [TimeInterval], cadera: [Double], tiemposDeRodilla: [TimeInterval], rodilla: [Double]) {
        self.lado = lado
        self.tiemposDeCadera = tiemposDeCadera
        self.cadera = cadera
        self.tiemposDeRodilla = tiemposDeRodilla
        self.rodilla = rodilla
    }

    /// Los ángulos más cercanos a un instante. Cada uno es nil si no hay ninguna medición a menos de `tolerancia` segundos.
    func angulos(en tiempo: TimeInterval, tolerancia: TimeInterval = 0.2) -> AngulosDeLaPierna {
        AngulosDeLaPierna(
            cadera: Self.valor(en: tiempo, tiempos: tiemposDeCadera, valores: cadera, tolerancia: tolerancia),
            rodilla: Self.valor(en: tiempo, tiempos: tiemposDeRodilla, valores: rodilla, tolerancia: tolerancia)
        )
    }

    private static func valor(en tiempo: TimeInterval, tiempos: [TimeInterval], valores: [Double], tolerancia: TimeInterval) -> Double? {
        guard let mejor = tiempos.indices.min(by: { abs(tiempos[$0] - tiempo) < abs(tiempos[$1] - tiempo) }),
              abs(tiempos[mejor] - tiempo) <= tolerancia else { return nil }
        return valores[mejor]
    }
}

enum MedidorDeAngulos {
    /// Por debajo de esta confianza, Vision está adivinando: el punto no se usa para medir un ángulo.
    static let confianzaMinima = 0.3

    /// El lado del cuerpo que Vision detectó con más confianza en todo el video (hombro, cadera, rodilla y tobillo).
    static func ladoMasVisible(_ fotogramas: [Fotograma]) -> LadoDelCuerpo {
        func total(_ lado: LadoDelCuerpo) -> Double {
            fotogramas.reduce(0) { suma, fotograma in
                suma + [lado.hombro, lado.cadera, lado.rodilla, lado.tobillo].reduce(0) { $0 + (fotograma.confianzas[$1] ?? 0) }
            }
        }
        return total(.derecho) > total(.izquierdo) ? .derecho : .izquierdo
    }

    /// Los ángulos de un cuadro.
    /// - Parameter aspecto: ancho / alto del video ya girado (un video vertical de iPhone 1080×1920 es 0,5625).
    static func angulos(_ fotograma: Fotograma, lado: LadoDelCuerpo, aspecto: Double) -> AngulosDeLaPierna {
        func punto(_ nombre: NombreArticulacion) -> CGPoint? {
            guard let p = fotograma.puntos[nombre], (fotograma.confianzas[nombre] ?? 0) >= confianzaMinima else { return nil }
            return CGPoint(x: p.x * aspecto, y: p.y)
        }
        let hombro = punto(lado.hombro)
        let cadera = punto(lado.cadera)
        let rodilla = punto(lado.rodilla)
        let tobillo = punto(lado.tobillo)
        return AngulosDeLaPierna(
            cadera: zip3(hombro, cadera, rodilla).map { $0.angulo(vertice: $1, hasta: $2) },
            rodilla: zip3(cadera, rodilla, tobillo).map { $0.angulo(vertice: $1, hasta: $2) }
        )
    }

    /// Los ángulos de todo el video, suavizados con una mediana móvil (si no, el número tiembla en cada cuadro).
    static func serie(
        _ fotogramas: [Fotograma],
        lado: LadoDelCuerpo? = nil,
        aspecto: Double,
        ventanaDeSuavizado: TimeInterval = 0.2
    ) -> SerieDeAngulos {
        let elegido = lado ?? ladoMasVisible(fotogramas)
        let ordenados = fotogramas.sorted { $0.timestamp < $1.timestamp }
        var tiemposDeCadera: [TimeInterval] = []
        var cadera: [Double] = []
        var tiemposDeRodilla: [TimeInterval] = []
        var rodilla: [Double] = []
        for fotograma in ordenados {
            let medidos = angulos(fotograma, lado: elegido, aspecto: aspecto)
            if let valor = medidos.cadera { tiemposDeCadera.append(fotograma.timestamp); cadera.append(valor) }
            if let valor = medidos.rodilla { tiemposDeRodilla.append(fotograma.timestamp); rodilla.append(valor) }
        }
        return SerieDeAngulos(
            lado: elegido,
            tiemposDeCadera: tiemposDeCadera,
            cadera: suavizarConMediana(cadera, tiempos: tiemposDeCadera, ventana: ventanaDeSuavizado),
            tiemposDeRodilla: tiemposDeRodilla,
            rodilla: suavizarConMediana(rodilla, tiempos: tiemposDeRodilla, ventana: ventanaDeSuavizado)
        )
    }

    private static func zip3(_ a: CGPoint?, _ b: CGPoint?, _ c: CGPoint?) -> (CGPoint, CGPoint, CGPoint)? {
        guard let a, let b, let c else { return nil }
        return (a, b, c)
    }
}
