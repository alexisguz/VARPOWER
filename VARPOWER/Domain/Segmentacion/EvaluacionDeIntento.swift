import Foundation

struct EvaluacionDeIntento {
    let segmento: SegmentoDeIntento
    let validacion: ResultadoValidacion
    let suelta: SueltaDeBarra?
}

enum ErrorDeEvaluacion: Error, Equatable {
    case segmentacion(ErrorDeSegmentacion)
    case senalInterrumpida
}

func evaluarIntento(
    _ tipo: TipoLevantamiento,
    secuencia: [Fotograma],
    rango: ClosedRange<TimeInterval>? = nil,
    parametros: ParametrosDeSegmentacion = .porDefecto
) -> Result<EvaluacionDeIntento, ErrorDeEvaluacion> {
    var segmentacion = segmentar(tipo, secuencia: secuencia, rango: rango, parametros: parametros)

    if tipo == .pesoMuerto {
        let disponibles = secuencia.filter { rango?.contains($0.timestamp) ?? true }
        let sueltas = detectarSueltaDeBarra(disponibles)
        if let posterior = levantamientoPosterior(a: sueltas, en: disponibles, parametros: parametros) {
            segmentacion = .success(posterior)
        } else if let suelta = sueltas.first(where: { candidata in
            guard case .success(let tramo) = segmentacion else { return true }
            return candidata.tiempo >= tramo.inicio && candidata.tiempo <= tramo.fin
        }) {
            return .success(evaluacionNula(por: suelta, en: disponibles))
        }
    }

    switch segmentacion {
    case .failure(let error):
        return .failure(.segmentacion(error))
    case .success(let tramo):
        guard tramo.huecoMaximoDeLaSenal <= parametros.huecoMaximoAceptable else {
            return .failure(.senalInterrumpida)
        }
        let validacion = validar(tipo, secuencia: recortar(secuencia, a: tramo))
        return .success(EvaluacionDeIntento(segmento: tramo, validacion: validacion, suelta: nil))
    }
}

private func levantamientoPosterior(
    a sueltas: [SueltaDeBarra],
    en secuencia: [Fotograma],
    parametros: ParametrosDeSegmentacion
) -> SegmentoDeIntento? {
    guard let ultima = sueltas.last else { return nil }
    let despues = secuencia.filter { $0.timestamp > ultima.tiempo }
    guard case .success(let tramo) = segmentar(.pesoMuerto, secuencia: despues, parametros: parametros),
          seguirLaBarra(despues).agarres.contains(where: { $0 < tramo.tiempoDelExtremo }) else { return nil }
    return tramo
}

private func evaluacionNula(por suelta: SueltaDeBarra, en secuencia: [Fotograma]) -> EvaluacionDeIntento {
    let primero = secuencia.first?.timestamp ?? 0
    let ultimo = secuencia.last?.timestamp ?? suelta.tiempo
    let tramo = SegmentoDeIntento(
        inicio: max(primero, suelta.tiempoDelAgarre - 0.5),
        fin: min(ultimo, suelta.tiempo + 1),
        tiempoDelExtremo: suelta.tiempo,
        recorrido: 0,
        ascensoCompleto: true,
        repeticionesDetectadas: 1
    )
    let validacion = ResultadoValidacion(reglas: [
        EvaluacionDeRegla(.controlDeLaBarra, .noCumple(.barraSoltada(alturaSobreLaCadera: suelta.alturaSobreLaCadera)))
    ])
    return EvaluacionDeIntento(segmento: tramo, validacion: validacion, suelta: suelta)
}
