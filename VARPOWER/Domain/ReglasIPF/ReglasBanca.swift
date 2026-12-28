import Foundation
import CoreGraphics

nonisolated struct PosicionSeguida: Codable, Equatable, Sendable {
    let tiempo: TimeInterval
    let centroX: Double
    let centroY: Double
    let ancho: Double
    let alto: Double
    let confianza: Double

    var caja: CGRect { CGRect(x: centroX - ancho / 2, y: centroY - alto / 2, width: ancho, height: alto) }
}

nonisolated struct SeguimientoDeBanca: Codable, Equatable, Sendable {
    let diametroDelDisco: Double
    let discoCercano: [PosicionSeguida]
    var discoLejano: [PosicionSeguida] = []
    var cadera: [PosicionSeguida] = []
}

struct ParametrosDeBanca {
    var pausaMinima: TimeInterval = 1.0
    var toleranciaDeQuietud = 0.03
    var bandaDelFondo = 0.08
    var caidaMaximaEnLaSubida = 0.05
    var finDeLaSubida = 0.95
    var subidaMaximaDeLaCadera = 0.07
    var recorridoMinimoDelLejano = 0.25
    var confianzaMinima = 0.25
    var huecoMaximo: TimeInterval = 0.3
    var ventanaDeSuavizado: TimeInterval = 0.2
    var ventanaDeSuavizadoDeLaPausa: TimeInterval = 0.12
    var duracionMaximaDelBloqueoFinal: TimeInterval = 3
    var desplazamientoParaGuardar = 0.17

    static let porDefecto = ParametrosDeBanca()
}

struct MedicionDePausa: Equatable {
    let duracion: TimeInterval
    let inicio: TimeInterval
    let fin: TimeInterval
}

struct MedicionDeDescenso: Equatable {
    let caida: Double
    let tiempo: TimeInterval
}

struct MedicionDeCadera: Equatable {
    let subida: Double
    let tiempo: TimeInterval
}

struct EvaluacionDeBanca {
    let segmento: SegmentoDeIntento
    let validacion: ResultadoValidacion
    let pausa: MedicionDePausa?
    let descensoCercano: MedicionDeDescenso?
    let descensoLejano: MedicionDeDescenso?
    let cadera: MedicionDeCadera?
}

private struct Serie {
    let tiempos: [TimeInterval]
    let valores: [Double]

    init(_ posiciones: [PosicionSeguida], parametros: ParametrosDeBanca, ventana: TimeInterval, valor: (PosicionSeguida) -> Double) {
        let utiles = posiciones.filter { $0.confianza >= parametros.confianzaMinima }.sorted { $0.tiempo < $1.tiempo }
        tiempos = utiles.map(\.tiempo)
        valores = suavizarConMediana(utiles.map(valor), tiempos: tiempos, ventana: ventana)
    }

    func indices(en rango: ClosedRange<TimeInterval>) -> [Int] {
        tiempos.indices.filter { rango.contains(tiempos[$0]) }
    }

    func cubre(_ rango: ClosedRange<TimeInterval>, huecoMaximo: TimeInterval) -> Bool {
        let dentro = indices(en: rango).map { tiempos[$0] }
        guard let primero = dentro.first, let ultimo = dentro.last else { return false }
        return primero - rango.lowerBound <= huecoMaximo
            && rango.upperBound - ultimo <= huecoMaximo
            && zip(dentro, dentro.dropFirst()).allSatisfy { $1 - $0 <= huecoMaximo }
    }

    func mediana(en rango: ClosedRange<TimeInterval>) -> Double? {
        let ordenados = indices(en: rango).map { valores[$0] }.sorted()
        return ordenados.isEmpty ? nil : ordenados[ordenados.count / 2]
    }
}

func curvaDeLaBarra(_ seguimiento: SeguimientoDeBanca, parametros: ParametrosDeBanca = .porDefecto) -> [MuestraDeAltura] {
    guard seguimiento.diametroDelDisco > 0 else { return [] }
    return seguimiento.discoCercano
        .filter { $0.confianza >= parametros.confianzaMinima }
        .sorted { $0.tiempo < $1.tiempo }
        .map { MuestraDeAltura(timestamp: $0.tiempo, altura: $0.centroY / seguimiento.diametroDelDisco) }
}

private func medirQuietud(
    _ serie: Serie,
    en rango: ClosedRange<TimeInterval>,
    fondo: Double,
    recorrido: Double,
    parametros: ParametrosDeBanca
) -> MedicionDePausa? {
    let indices = serie.indices(en: rango)
    guard !indices.isEmpty, recorrido > 0 else { return nil }
    let techo = fondo + parametros.bandaDelFondo * recorrido
    let tolerancia = parametros.toleranciaDeQuietud * recorrido
    var mejor: MedicionDePausa?

    for (posicion, i) in indices.enumerated() {
        var minimo = serie.valores[i]
        var maximo = serie.valores[i]
        var anterior = i
        for j in indices[posicion...] {
            minimo = min(minimo, serie.valores[j])
            maximo = max(maximo, serie.valores[j])
            if maximo - minimo > tolerancia || maximo > techo || serie.tiempos[j] - serie.tiempos[anterior] > parametros.huecoMaximo { break }
            anterior = j
            let duracion = serie.tiempos[j] - serie.tiempos[i]
            if duracion > (mejor?.duracion ?? -1) {
                mejor = MedicionDePausa(duracion: duracion, inicio: serie.tiempos[i], fin: serie.tiempos[j])
            }
        }
    }
    return mejor ?? MedicionDePausa(duracion: 0, inicio: rango.lowerBound, fin: rango.lowerBound)
}

private func medirDescenso(_ serie: Serie, en rango: ClosedRange<TimeInterval>, recorrido: Double) -> MedicionDeDescenso? {
    let indices = serie.indices(en: rango)
    guard let primero = indices.first, recorrido > 0 else { return nil }
    var techo = serie.valores[primero]
    var peor = MedicionDeDescenso(caida: 0, tiempo: serie.tiempos[primero])
    for i in indices {
        techo = max(techo, serie.valores[i])
        let caida = (techo - serie.valores[i]) / recorrido
        if caida > peor.caida { peor = MedicionDeDescenso(caida: caida, tiempo: serie.tiempos[i]) }
    }
    return peor
}

func evaluarBanca(
    _ seguimiento: SeguimientoDeBanca,
    parametros: ParametrosDeBanca = .porDefecto,
    segmentacion: ParametrosDeSegmentacion = .porDefecto
) -> Result<EvaluacionDeBanca, ErrorDeEvaluacion> {
    let tramo: SegmentoDeIntento
    switch segmentarIntento(curvaDeLaBarra(seguimiento, parametros: parametros), extremo: .minimo, parametros: segmentacion) {
    case .failure(let error): return .failure(.segmentacion(error))
    case .success(let encontrado): tramo = encontrado
    }
    guard tramo.huecoMaximoDeLaSenal <= segmentacion.huecoMaximoAceptable else { return .failure(.senalInterrumpida) }

    let altura = { (posicion: PosicionSeguida) in posicion.centroY }
    let cercano = Serie(seguimiento.discoCercano, parametros: parametros, ventana: parametros.ventanaDeSuavizado, valor: altura)
    let cercanoParaPausa = Serie(seguimiento.discoCercano, parametros: parametros, ventana: parametros.ventanaDeSuavizadoDeLaPausa, valor: altura)
    let intervalo = tramo.inicio...tramo.fin

    guard let indiceDelFondo = cercano.indices(en: intervalo).min(by: { cercano.valores[$0] < cercano.valores[$1] }) else {
        return .failure(.segmentacion(.datosInsuficientes))
    }
    let tiempoDelFondo = cercano.tiempos[indiceDelFondo]
    let fondo = cercano.valores[indiceDelFondo]
    let arriba = cercano.indices(en: intervalo.lowerBound...tiempoDelFondo).map { cercano.valores[$0] }.max() ?? fondo
    let recorrido = arriba - fondo
    guard recorrido > 0 else { return .failure(.segmentacion(.recorridoInsuficiente)) }

    let pausa = medirQuietud(cercanoParaPausa, en: intervalo, fondo: fondo, recorrido: recorrido, parametros: parametros)

    let despues = cercano.tiempos.indices.filter { cercano.tiempos[$0] >= tiempoDelFondo }
    let llegada = despues.first { cercano.valores[$0] >= fondo + parametros.finDeLaSubida * recorrido }
    let finDeLaSubida = llegada.map { cercano.tiempos[$0] } ?? tramo.fin
    let salida = despues.last { cercano.tiempos[$0] < finDeLaSubida && cercano.valores[$0] < fondo + 0.05 * recorrido }
    let subida = (salida.map { cercano.tiempos[$0] } ?? tiempoDelFondo)...finDeLaSubida

    let descensoCercano = cercano.cubre(subida, huecoMaximo: parametros.huecoMaximo)
        ? medirDescenso(cercano, en: subida, recorrido: recorrido) : nil

    let lejano = Serie(seguimiento.discoLejano, parametros: parametros, ventana: parametros.ventanaDeSuavizado, valor: altura)
    let inicial = tramo.inicio...min(tramo.inicio + 0.5, tiempoDelFondo)
    var descensoLejano: MedicionDeDescenso?
    if lejano.cubre(subida, huecoMaximo: parametros.huecoMaximo), let arribaDelLejano = lejano.mediana(en: inicial),
       let fondoDelLejano = lejano.indices(en: intervalo).map({ lejano.valores[$0] }).min() {
        let recorridoDelLejano = arribaDelLejano - fondoDelLejano
        if recorridoDelLejano >= parametros.recorridoMinimoDelLejano * recorrido {
            descensoLejano = medirDescenso(lejano, en: subida, recorrido: recorridoDelLejano)
        }
    }

    let finDelBloqueo = finDelBloqueoFinal(seguimiento, cercano: cercano, desde: finDeLaSubida, fondo: fondo, recorrido: recorrido, parametros: parametros)
    let cadera = medirCadera(seguimiento, desde: tramo.inicio, hasta: max(finDelBloqueo, tramo.fin), parametros: parametros)

    var reglas: [EvaluacionDeRegla] = []

    if let pausa {
        let cumple = pausa.duracion >= parametros.pausaMinima - 0.001
        reglas.append(EvaluacionDeRegla(.pausaEnPecho, cumple ? .cumple : .noCumple(.sinPausaEnPecho(tiempoReal: pausa.duracion))))
    } else {
        reglas.append(EvaluacionDeRegla(.pausaEnPecho, .noEvaluable))
    }

    let caidas = [(descensoCercano, false), (descensoLejano, true)]
        .compactMap { medicion, esLejano in medicion.map { (caida: $0.caida, lejano: esLejano) } }
    if let peor = caidas.max(by: { $0.caida < $1.caida }), peor.caida > parametros.caidaMaximaEnLaSubida {
        reglas.append(EvaluacionDeRegla(.descensoEnLaSubida, .noCumple(.descensoEnLaSubida(caida: peor.caida, ladoLejano: peor.lejano))))
    } else {
        let seVieronLosDos = descensoCercano != nil && descensoLejano != nil
        reglas.append(EvaluacionDeRegla(.descensoEnLaSubida, seVieronLosDos ? .cumple : .noEvaluable))
    }

    if let medicion = cadera.medicion, medicion.subida > parametros.subidaMaximaDeLaCadera {
        reglas.append(EvaluacionDeRegla(.gluteosEnBanco, .noCumple(.gluteosDespegados(diferenciaAltura: medicion.subida))))
    } else {
        reglas.append(EvaluacionDeRegla(.gluteosEnBanco, cadera.completa ? .cumple : .noEvaluable))
    }

    return .success(EvaluacionDeBanca(
        segmento: tramo,
        validacion: ResultadoValidacion(reglas: reglas),
        pausa: pausa,
        descensoCercano: descensoCercano,
        descensoLejano: descensoLejano,
        cadera: cadera.medicion
    ))
}

private func finDelBloqueoFinal(
    _ seguimiento: SeguimientoDeBanca,
    cercano: Serie,
    desde finDeLaSubida: TimeInterval,
    fondo: Double,
    recorrido: Double,
    parametros: ParametrosDeBanca
) -> TimeInterval {
    let horizontal = Serie(seguimiento.discoCercano, parametros: parametros, ventana: parametros.ventanaDeSuavizado) { $0.centroX }
    let ancho = seguimiento.discoCercano.map(\.ancho).sorted()
    let anchoDelDisco = ancho.isEmpty ? 0 : ancho[ancho.count / 2]
    let limite = finDeLaSubida + parametros.duracionMaximaDelBloqueoFinal
    let referencia = horizontal.mediana(en: (finDeLaSubida + 0.3)...(finDeLaSubida + 0.7))

    var ultimo = finDeLaSubida
    for i in cercano.tiempos.indices where cercano.tiempos[i] > finDeLaSubida && cercano.tiempos[i] <= limite {
        if cercano.valores[i] < fondo + 0.85 * recorrido { break }
        if let referencia, cercano.tiempos[i] > finDeLaSubida + 0.5,
           abs(horizontal.valores[i] - referencia) > parametros.desplazamientoParaGuardar * anchoDelDisco { break }
        ultimo = cercano.tiempos[i]
    }
    return ultimo
}

private func medirCadera(
    _ seguimiento: SeguimientoDeBanca,
    desde inicio: TimeInterval,
    hasta fin: TimeInterval,
    parametros: ParametrosDeBanca
) -> (medicion: MedicionDeCadera?, completa: Bool) {
    let serie = Serie(seguimiento.cadera, parametros: parametros, ventana: parametros.ventanaDeSuavizado) { $0.centroY }
    guard seguimiento.diametroDelDisco > 0, let base = serie.mediana(en: inicio...(inicio + 0.5)) else { return (nil, false) }
    let indices = serie.indices(en: inicio...fin)
    guard let masAlto = indices.max(by: { serie.valores[$0] < serie.valores[$1] }) else { return (nil, false) }
    let subida = max(serie.valores[masAlto] - base, 0) / seguimiento.diametroDelDisco
    return (
        MedicionDeCadera(subida: subida, tiempo: serie.tiempos[masAlto]),
        serie.cubre(inicio...fin, huecoMaximo: parametros.huecoMaximo)
    )
}
