import Foundation
import CoreGraphics

func validarSentadilla(_ secuencia: [Fotograma]) -> ResultadoValidacion {
    ResultadoValidacion(reglas: [
        EvaluacionDeRegla(.profundidad, verificacion: verificarProfundidad(secuencia)),
        EvaluacionDeRegla(.rebote, verificacion: verificarRebote(secuencia))
    ])
}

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

private func deficitProfundidad(
    _ fotograma: Fotograma,
    cadera: NombreArticulacion,
    rodilla: NombreArticulacion,
    escala: Double
) -> Double? {
    guard let pCadera = fotograma.puntos[cadera], let pRodilla = fotograma.puntos[rodilla] else { return nil }
    return Double(pCadera.y - pRodilla.y) / escala
}

struct MedicionDeRebote: Equatable {
    let peorCaida: Double
    let tiempoDeLaCaida: TimeInterval
    let tiempoDelFondo: TimeInterval
    let tiempoDelRetorno: TimeInterval?
}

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

func verificarRebote(_ secuencia: [Fotograma], toleranciaRebote: Double = 0.05) -> ViolacionRegla? {
    guard let medicion = medirReboteDeLaCadera(secuencia) else { return .datosInsuficientes }
    return medicion.peorCaida > toleranciaRebote ? .reboteEnFondo : nil
}
