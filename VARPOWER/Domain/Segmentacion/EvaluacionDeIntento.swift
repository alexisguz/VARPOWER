import Foundation

/// El intento ya evaluado: qué tramo se analizó y qué dicen las reglas.
struct EvaluacionDeIntento {
    let segmento: SegmentoDeIntento
    let validacion: ResultadoValidacion
    /// Presente si el intento es nulo porque se soltó la barra (solo peso muerto).
    let suelta: SueltaDeBarra?
}

enum ErrorDeEvaluacion: Error, Equatable {
    case segmentacion(ErrorDeSegmentacion)
    /// Dentro del tramo se perdió de vista el punto que se sigue por demasiado tiempo.
    case senalInterrumpida
}

/// Segmentación + reglas. La usan el análisis y la pantalla visual, para que nunca den veredictos distintos.
///
/// En el peso muerto, antes de exigir un levantamiento completo se busca si se soltó la barra: en ese caso el
/// movimiento casi nunca está "completo" (el atleta se para sin la barra) y el intento es nulo, no inanalizable.
/// Cuentan las sueltas que caen dentro del intento; si no se encontró ningún intento completo, la primera.
/// Si DESPUÉS de una suelta el atleta vuelve a agarrar la barra y completa un levantamiento limpio, el intento es
/// ese último (lo anterior fue acomodarse: las manos arriba se confunden con la barra subiendo).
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
        // Con un hueco largo, las reglas estarían midiendo datos que no existen.
        guard tramo.huecoMaximoDeLaSenal <= parametros.huecoMaximoAceptable else {
            return .failure(.senalInterrumpida)
        }
        let validacion = validar(tipo, secuencia: recortar(secuencia, a: tramo))
        return .success(EvaluacionDeIntento(segmento: tramo, validacion: validacion, suelta: nil))
    }
}

/// Un levantamiento completo, con su propio agarre y sin sueltas, que empieza después de la última suelta.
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

/// Si se soltó la barra no hace falta mirar nada más: el intento es nulo. El tramo va desde que la tenía agarrada
/// en el piso hasta un segundo después de soltarla.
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
    let validacion = ResultadoValidacion(
        esValido: false,
        violaciones: [.barraSoltada(alturaSobreLaCadera: suelta.alturaSobreLaCadera)],
        fotogramasDestacados: []
    )
    return EvaluacionDeIntento(segmento: tramo, validacion: validacion, suelta: suelta)
}
