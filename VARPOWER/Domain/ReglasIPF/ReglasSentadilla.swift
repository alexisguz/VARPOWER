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
    guard let escala = escalaCorporal(fotograma), escala > 0 else {
        return .datosInsuficientes
    }

    let deficits = [
        deficitProfundidad(fotograma, cadera: .caderaIzquierda, rodilla: .rodillaIzquierda, escala: escala),
        deficitProfundidad(fotograma, cadera: .caderaDerecha, rodilla: .rodillaDerecha, escala: escala)
    ].compactMap { $0 }

    guard let menorDeficit = deficits.min() else { return .datosInsuficientes }
    if menorDeficit < 0 { return nil }
    return .profundidadInsuficiente(deficit: menorDeficit)
}

/// Distancia vertical entre la cadera y la rodilla, normalizada por la escala
/// corporal. Negativa = la cadera quedó por DEBAJO de la rodilla (profundidad ok);
/// positiva = le faltó bajar esa fracción de la escala. nil si falta algún punto.
/// (Coordenadas Vision: Y crece hacia arriba, ver `estaPorDebajoDe`.)
private func deficitProfundidad(
    _ fotograma: Fotograma,
    cadera: NombreArticulacion,
    rodilla: NombreArticulacion,
    escala: Double
) -> Double? {
    guard let pCadera = fotograma.puntos[cadera], let pRodilla = fotograma.puntos[rodilla] else { return nil }
    return Double(pCadera.y - pRodilla.y) / escala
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
