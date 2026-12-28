import Foundation
import CoreGraphics

extension CGPoint {

    func distancia(hasta otro: CGPoint) -> Double {
        let dx = Double(x - otro.x)
        let dy = Double(y - otro.y)
        return (dx * dx + dy * dy).squareRoot()
    }

    func puntoMedio(con otro: CGPoint) -> CGPoint {
        CGPoint(x: (x + otro.x) / 2, y: (y + otro.y) / 2)
    }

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

    func estaPorDebajoDe(_ otro: CGPoint) -> Bool {
        self.y < otro.y
    }
}

func extraerSerie(_ secuencia: [Fotograma], obtenerPunto: (Fotograma) -> CGPoint?) -> [MuestraTemporal] {
    secuencia.map { MuestraTemporal(timestamp: $0.timestamp, punto: obtenerPunto($0)) }
}

func velocidad(_ m1: MuestraTemporal, _ m2: MuestraTemporal) -> Double? {
    guard let p1 = m1.punto, let p2 = m2.punto else { return nil }
    let distancia = p1.distancia(hasta: p2)
    let tiempo = m2.timestamp - m1.timestamp
    guard tiempo > 0 else { return nil }
    return distancia / tiempo
}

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

func escalaCorporal(_ fotograma: Fotograma) -> Double? {
    guard let hombro = puntoBilateral(fotograma, izquierda: .hombroIzquierdo, derecha: .hombroDerecho),
          let cadera = puntoBilateral(fotograma, izquierda: .caderaIzquierda, derecha: .caderaDerecha) else {
        return nil
    }
    return hombro.distancia(hasta: cadera)
}

func puntoBarra(_ fotograma: Fotograma) -> CGPoint? {
    puntoBilateral(fotograma, izquierda: .muñecaIzquierda, derecha: .muñecaDerecha)
}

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
