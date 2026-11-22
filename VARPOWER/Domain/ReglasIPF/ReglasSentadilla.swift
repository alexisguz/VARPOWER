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

/// Cuánto bajó la cadera de nuevo después del fondo, medido sobre la curva suavizada.
struct MedicionDeRebote: Equatable {
    /// Mayor bajada, en escalas corporales, desde el punto más alto alcanzado DESPUÉS del fondo.
    let peorCaida: Double
    let tiempoDeLaCaida: TimeInterval
    let tiempoDelFondo: TimeInterval
    /// Cuándo la cadera volvió a la altura de pie (fin del ascenso). nil si el video termina antes.
    let tiempoDelRetorno: TimeInterval?
}

/// Mide el rebote en la cadera. Es más robusta que comparar cuadro contra cuadro:
///  1. Suaviza la curva con una mediana corta (ignora el temblor de Vision y los cuadros sueltos erróneos).
///  2. Mide la bajada desde el punto más alto alcanzado después del fondo (no entre dos cuadros seguidos),
///     así una bajada real se detecta aunque ocurra de a poco.
///  3. Solo mira el ASCENSO: desde el fondo hasta que la cadera vuelve a la altura de pie. Lo que pasa
///     después (balanceo, dar un paso) ya no es parte del levantamiento.
func medirReboteDeLaCadera(
    _ secuencia: [Fotograma],
    ventanaDeSuavizado: TimeInterval = 0.12,
    bandaDeReposo: Double = 0.05
) -> MedicionDeRebote? {
    let escalas = secuencia.compactMap { escalaCorporal($0) }.filter { $0 > 0 }.sorted()
    guard !escalas.isEmpty else { return nil }
    let escala = escalas[escalas.count / 2]

    let muestras = secuencia.compactMap { fotograma in
        puntoBilateral(fotograma, izquierda: .caderaIzquierda, derecha: .caderaDerecha)
            .map { (tiempo: fotograma.timestamp, altura: Double($0.y) / escala) }
    }.sorted { $0.tiempo < $1.tiempo }
    guard muestras.count >= 3 else { return nil }

    let tiempos = muestras.map(\.tiempo)
    let curva = suavizarConMediana(muestras.map(\.altura), tiempos: tiempos, ventana: ventanaDeSuavizado)
    guard let fondo = curva.indices.min(by: { curva[$0] < curva[$1] }) else { return nil }

    let referencia = curva[0...fondo].max() ?? curva[fondo]
    let recorrido = referencia - curva[fondo]
    guard recorrido > 0 else { return nil }

    // Fin del ascenso: el primer cuadro después del fondo que vuelve a la banda de pie.
    let umbralDePie = referencia - bandaDeReposo * recorrido
    let retorno = curva.indices.first { $0 > fondo && curva[$0] >= umbralDePie }
    let ultimo = retorno ?? (curva.count - 1)

    var techo = curva[fondo]
    var peor = 0.0
    var tiempoDePeor = tiempos[fondo]
    if fondo < ultimo {
        for i in (fondo + 1)...ultimo {
            techo = max(techo, curva[i])
            if techo - curva[i] > peor {
                peor = techo - curva[i]
                tiempoDePeor = tiempos[i]
            }
        }
    }
    return MedicionDeRebote(
        peorCaida: peor,
        tiempoDeLaCaida: tiempoDePeor,
        tiempoDelFondo: tiempos[fondo],
        tiempoDelRetorno: retorno.map { tiempos[$0] }
    )
}

/// Después de llegar al punto más bajo, la cadera no debería volver a bajar mientras el atleta sube:
/// eso es un rebote (o doble rebote) en el fondo. La tolerancia (5% de la distancia hombro-cadera)
/// es una estimación a calibrar con más video real.
func verificarRebote(_ secuencia: [Fotograma], toleranciaRebote: Double = 0.05) -> ViolacionRegla? {
    guard let medicion = medirReboteDeLaCadera(secuencia) else { return .datosInsuficientes }
    return medicion.peorCaida > toleranciaRebote ? .reboteEnFondo : nil
}
