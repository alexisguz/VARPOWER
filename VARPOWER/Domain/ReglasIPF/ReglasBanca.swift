import Foundation
import CoreGraphics

// MARK: - HU-004: Validación de press de banca

func validarPressBanca(_ secuencia: [Fotograma]) -> ResultadoValidacion {
    let violaciones = [
        verificarGluteosEnBanco(secuencia),
        verificarPausaEnPecho(secuencia)
    ].compactMap { $0 }

    return ResultadoValidacion(esValido: violaciones.isEmpty, violaciones: violaciones, fotogramasDestacados: [])
}

/// Vision no detecta el banco como objeto, así que se aproxima comparando la
/// posición de la cadera contra su propia posición inicial (apoyada).
func verificarGluteosEnBanco(_ secuencia: [Fotograma]) -> ViolacionRegla? {
    let serieCadera = extraerSerie(secuencia) { puntoBilateral($0, izquierda: .caderaIzquierda, derecha: .caderaDerecha) }

    guard let posicionInicial = serieCadera.first(where: { $0.punto != nil })?.punto,
          let primerFotogramaValido = secuencia.first(where: { escalaCorporal($0) != nil }),
          let escala = escalaCorporal(primerFotogramaValido) else {
        return .datosInsuficientes
    }

    let sePespegoAlgunaVez = serieCadera.contains { muestra in
        guard let p = muestra.punto else { return false }
        return p.distancia(hasta: posicionInicial) > escala * 0.10 // umbral a calibrar
    }
    return sePespegoAlgunaVez ? .gluteosDespegados : nil
}

/// La barra tiene que TOCAR el pecho (no solo estar a esa altura) y quedarse
/// quieta ahí un tiempo mínimo. Las dos condiciones se exigen juntas, frame a
/// frame, para no contar como pausa un momento de quietud en otra parte del recorrido.
func verificarPausaEnPecho(_ secuencia: [Fotograma], duracionMinima: TimeInterval = 0.75) -> ViolacionRegla? {
    guard secuencia.count >= 2 else { return .datosInsuficientes }

    var tiempoEnPausa: TimeInterval = 0

    for i in 1..<secuencia.count {
        let anterior = secuencia[i - 1]
        let actual = secuencia[i]

        guard let escala = escalaCorporal(actual),
              let tocando = estaTocandoElPecho(actual, escala: escala),
              let barraAnterior = puntoBarra(anterior),
              let barraActual = puntoBarra(actual) else {
            tiempoEnPausa = 0
            continue
        }

        let dt = actual.timestamp - anterior.timestamp
        let velocidadBarra = barraAnterior.distancia(hasta: barraActual) / dt

        if tocando && velocidadBarra < escala * 0.05 {
            tiempoEnPausa += dt
            if tiempoEnPausa >= duracionMinima { return nil }
        } else {
            tiempoEnPausa = 0
        }
    }

    return .sinPausaEnPecho
}
