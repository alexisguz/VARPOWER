import Foundation
import CoreGraphics

// MARK: - HU-004: Validación de peso muerto

func validarPesoMuerto(_ secuencia: [Fotograma]) -> ResultadoValidacion {
    let violaciones = [
        verificarBloqueoRodilla(secuencia),
        verificarControlAlDevolver(secuencia)
    ].compactMap { $0 }

    return ResultadoValidacion(esValido: violaciones.isEmpty, violaciones: violaciones, fotogramasDestacados: [])
}

/// El "lockout" (posición final de pie) no es necesariamente el último frame
/// del video, porque la secuencia sigue hasta que el atleta devuelve la barra
/// al piso. Por eso se busca el momento en que la cadera llega más ARRIBA (el
/// pico de extensión de cadera), y ahí se mide el ángulo de rodilla.
/// (Corrección respecto al ejercicio que hicimos en el chat: ahí usábamos
/// directamente el último frame, que en un video real no es el lockout.)
func verificarBloqueoRodilla(_ secuencia: [Fotograma]) -> ViolacionRegla? {
    let serieCadera = extraerSerie(secuencia) { puntoBilateral($0, izquierda: .caderaIzquierda, derecha: .caderaDerecha) }

    guard let indiceLockout = indiceDelExtremo(serieCadera, buscarMinimo: false) else {
        return .datosInsuficientes
    }

    let fotograma = secuencia[indiceLockout]
    let izquierda = anguloRodilla(fotograma, cadera: .caderaIzquierda, rodilla: .rodillaIzquierda, tobillo: .tobilloIzquierdo)
    let derecha = anguloRodilla(fotograma, cadera: .caderaDerecha, rodilla: .rodillaDerecha, tobillo: .tobilloDerecho)

    if let i = izquierda, i >= 170 { return nil }
    if let d = derecha, d >= 170 { return nil }
    if izquierda == nil && derecha == nil { return .datosInsuficientes }

    let anguloMasCercanoAlBloqueo = [izquierda, derecha].compactMap { $0 }.max() ?? 0
    return .bloqueoIncompleto(anguloDetectado: anguloMasCercanoAlBloqueo)
}

/// Pérdida de control al devolver la barra: un pico de velocidad repentino en
/// el tramo final del intento, en vez de un descenso controlado.
/// (Luego analizar si sacamos esta validacion)
func verificarControlAlDevolver(_ secuencia: [Fotograma], ventanaFinal: TimeInterval = 1.0, factorUmbral: Double = 3.0) -> ViolacionRegla? {
    let serie = extraerSerie(secuencia, obtenerPunto: puntoBarra)

    guard let finalTs = serie.last(where: { $0.punto != nil })?.timestamp,
          let ultimoFotogramaValido = secuencia.last(where: { escalaCorporal($0) != nil }),
          let escala = escalaCorporal(ultimoFotogramaValido),
          escala > 0,
          serie.count >= 2 else {
        return .datosInsuficientes
    }

    var velocidadPico = 0.0 // en escalas corporales por segundo
    for i in 1..<serie.count where serie[i].timestamp >= finalTs - ventanaFinal {
        if let v = velocidad(serie[i - 1], serie[i]) {
            velocidadPico = max(velocidadPico, v / escala)
        }
    }
    return velocidadPico > factorUmbral ? .perdidaDeControl(velocidadPico: velocidadPico) : nil
}
