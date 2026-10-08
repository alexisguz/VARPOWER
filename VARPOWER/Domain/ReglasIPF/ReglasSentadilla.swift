import Foundation
import CoreGraphics

// MARK: - HU-004: Validación de sentadilla

func validarSentadilla(_ secuencia: [Fotograma]) -> ResultadoValidacion {
    let violaciones = [
        verificarProfundidad(secuencia),
        verificarRebote(secuencia)
    ].compactMap { $0 }

    return ResultadoValidacion(esValido: violaciones.isEmpty, violaciones: violaciones, fotogramasDestacados: [])
}

/// La cadera debe quedar, en algún momento del intento, por debajo del borde
/// superior de la rodilla. Basta con que un lado lo confirme (el otro puede
/// estar tapado por la barra o el propio cuerpo).
func verificarProfundidad(_ secuencia: [Fotograma]) -> ViolacionRegla? {
    let serieCadera = extraerSerie(secuencia) { puntoBilateral($0, izquierda: .caderaIzquierda, derecha: .caderaDerecha) }

    guard let indiceMinimo = indiceDelExtremo(serieCadera, buscarMinimo: true) else {
        return .datosInsuficientes
    }

    let fotograma = secuencia[indiceMinimo]
    let izquierda = confirmarProfundidad(fotograma, cadera: .caderaIzquierda, rodilla: .rodillaIzquierda)
    let derecha = confirmarProfundidad(fotograma, cadera: .caderaDerecha, rodilla: .rodillaDerecha)

    if izquierda == true || derecha == true { return nil }
    if izquierda == nil && derecha == nil { return .datosInsuficientes }
    return .profundidadInsuficiente(anguloDetectado: 0) // TODO: calcular el ángulo real (ver LEEME)
}

private func confirmarProfundidad(_ fotograma: Fotograma, cadera: NombreArticulacion, rodilla: NombreArticulacion) -> Bool? {
    guard let pCadera = fotograma.puntos[cadera], let pRodilla = fotograma.puntos[rodilla] else { return nil }
    return pCadera.estaPorDebajoDe(pRodilla)
}

/// Después de llegar al punto más bajo del intento, la cadera no debería
/// volver a bajar — eso es un rebote/doble rebote en el fondo.
func verificarRebote(_ secuencia: [Fotograma]) -> ViolacionRegla? {
    let serieCadera = extraerSerie(secuencia) { puntoBilateral($0, izquierda: .caderaIzquierda, derecha: .caderaDerecha) }

    guard let indiceMinimo = indiceDelExtremo(serieCadera, buscarMinimo: true),
          let escala = escalaCorporal(secuencia[indiceMinimo]) else {
        return .datosInsuficientes
    }

    let huboRebote = hayMovimientoEnReversa(serieCadera, desde: indiceMinimo, tolerancia: escala * 0.03)
    return huboRebote ? .reboteEnFondo : nil
}
