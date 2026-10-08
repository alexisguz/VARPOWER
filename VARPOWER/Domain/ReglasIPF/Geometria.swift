import Foundation
import CoreGraphics

// MARK: - Geometría básica sobre CGPoint

extension CGPoint {

    func distancia(hasta otro: CGPoint) -> Double {
        let dx = Double(x - otro.x)
        let dy = Double(y - otro.y)
        return (dx * dx + dy * dy).squareRoot()
    }

    func puntoMedio(con otro: CGPoint) -> CGPoint {
        CGPoint(x: (x + otro.x) / 2, y: (y + otro.y) / 2)
    }

    /// Ángulo (en grados) que forman self y "otro", con "vertice" como vértice.
    /// Usa atan2 combinando producto cruz y producto punto, en vez de acos del
    /// producto punto solo, para evitar NaN por errores de redondeo cerca de 0°/180°.
    func angulo(vertice: CGPoint, hasta otro: CGPoint) -> Double {
        let v1x = Double(self.x - vertice.x)
        let v1y = Double(self.y - vertice.y)
        let v2x = Double(otro.x - vertice.x)
        let v2y = Double(otro.y - vertice.y)

        let productoCruz = v1x * v2y - v1y * v2x
        let productoPunto = v1x * v2x + v1y * v2y

        let radianes = atan2(productoCruz, productoPunto)
        return abs(radianes * 180 / .pi)
    }

    /// OJO: asume el sistema de coordenadas de Vision, donde Y crece hacia ARRIBA
    /// (origen abajo a la izquierda). "self" está físicamente más abajo que "otro"
    /// si su Y es MENOR. Si en algún punto se migra a coordenadas de pantalla
    /// (Y crece hacia abajo), esta comparación hay que invertirla.
    func estaPorDebajoDe(_ otro: CGPoint) -> Bool {
        self.y < otro.y
    }
}

// MARK: - Análisis temporal sobre una secuencia de Fotogramas

/// Convierte una secuencia de Fotogramas en una serie de puntos, aplicando la
/// función que indica cómo sacar el punto de interés de cada Fotograma (puede
/// ser una articulación directa, o un punto derivado como la barra).
func extraerSerie(_ secuencia: [Fotograma], obtenerPunto: (Fotograma) -> CGPoint?) -> [MuestraTemporal] {
    secuencia.map { MuestraTemporal(timestamp: $0.timestamp, punto: obtenerPunto($0)) }
}

/// Velocidad entre dos muestras consecutivas, en unidades normalizadas por segundo.
func velocidad(_ m1: MuestraTemporal, _ m2: MuestraTemporal) -> Double? {
    guard let p1 = m1.punto, let p2 = m2.punto else { return nil }
    let distancia = p1.distancia(hasta: p2)
    let tiempo = m2.timestamp - m1.timestamp
    guard tiempo > 0 else { return nil }
    return distancia / tiempo
}

/// Índice del frame donde la serie alcanza su valor Y más bajo (buscarMinimo:
/// true) o más alto (false). nil si no hay ningún punto válido en toda la serie.
func indiceDelExtremo(_ serie: [MuestraTemporal], buscarMinimo: Bool) -> Int? {
    var mejorIndice: Int? = nil
    var mejorValor: CGFloat? = nil

    for (i, muestra) in serie.enumerated() {
        guard let punto = muestra.punto else { continue }
        if mejorValor == nil || (buscarMinimo ? punto.y < mejorValor! : punto.y > mejorValor!) {
            mejorValor = punto.y
            mejorIndice = i
        }
    }
    return mejorIndice
}

/// true si, desde "indice" en adelante, la serie vuelve a bajar más de
/// "tolerancia" respecto al frame anterior — el patrón de un rebote o una
/// pérdida de control.
func hayMovimientoEnReversa(_ serie: [MuestraTemporal], desde indice: Int, tolerancia: Double) -> Bool {
    guard indice < serie.count - 1 else { return false }
    for i in (indice + 1)..<serie.count {
        guard let anterior = serie[i - 1].punto, let actual = serie[i].punto else { continue }
        if Double(actual.y) < Double(anterior.y) - tolerancia {
            return true
        }
    }
    return false
}

// MARK: - Puntos derivados (bilaterales y aproximados)

/// Combina el lado izquierdo y derecho de una articulación: promedio si ambos
/// tienen confianza suficiente, el que esté disponible si solo hay uno, nil si
/// no hay ninguno.
func puntoBilateral(
    _ fotograma: Fotograma,
    izquierda: NombreArticulacion,
    derecha: NombreArticulacion,
    confianzaMinima: Double = 0.5
) -> CGPoint? {
    let pIzq = fotograma.puntos[izquierda]
    let cIzq = fotograma.confianzas[izquierda] ?? 0
    let pDer = fotograma.puntos[derecha]
    let cDer = fotograma.confianzas[derecha] ?? 0

    switch (pIzq != nil && cIzq >= confianzaMinima, pDer != nil && cDer >= confianzaMinima) {
    case (true, true): return pIzq!.puntoMedio(con: pDer!)
    case (true, false): return pIzq
    case (false, true): return pDer
    case (false, false): return nil
    }
}

/// Distancia hombro-cadera del propio atleta en ese frame, usada como "regla"
/// de referencia para que los umbrales de distancia/velocidad no dependan de
/// qué tan cerca está el atleta de la cámara.
func escalaCorporal(_ fotograma: Fotograma) -> Double? {
    guard let hombro = puntoBilateral(fotograma, izquierda: .hombroIzquierdo, derecha: .hombroDerecho),
          let cadera = puntoBilateral(fotograma, izquierda: .caderaIzquierda, derecha: .caderaDerecha) else {
        return nil
    }
    return hombro.distancia(hasta: cadera)
}

/// Vision no detecta la barra ni el pecho como objetos — se aproximan con
/// puntos del cuerpo. La barra ≈ punto medio de las muñecas (agarre simétrico,
/// exigido por el reglamento). El "pecho" ≈ punto medio de los hombros
/// (aproximación menos precisa, a calibrar con video real).
func puntoBarra(_ fotograma: Fotograma) -> CGPoint? {
    puntoBilateral(fotograma, izquierda: .muñecaIzquierda, derecha: .muñecaDerecha)
}

func puntoPecho(_ fotograma: Fotograma) -> CGPoint? {
    puntoBilateral(fotograma, izquierda: .hombroIzquierdo, derecha: .hombroDerecho)
}

func estaTocandoElPecho(_ fotograma: Fotograma, escala: Double) -> Bool? {
    guard let barra = puntoBarra(fotograma), let pecho = puntoPecho(fotograma) else { return nil }
    return barra.distancia(hasta: pecho) < escala * 0.15 // umbral a calibrar con video real
}

/// Ángulo de la rodilla (cadera-rodilla-tobillo, con la rodilla como vértice)
/// para un lado puntual del cuerpo.
func anguloRodilla(
    _ fotograma: Fotograma,
    cadera: NombreArticulacion,
    rodilla: NombreArticulacion,
    tobillo: NombreArticulacion
) -> Double? {
    guard let pCadera = fotograma.puntos[cadera],
          let pRodilla = fotograma.puntos[rodilla],
          let pTobillo = fotograma.puntos[tobillo] else {
        return nil
    }
    return pCadera.angulo(vertice: pRodilla, hasta: pTobillo)
}
