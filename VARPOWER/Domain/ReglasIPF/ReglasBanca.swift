import Foundation
import CoreGraphics

// MARK: - HU-004: Validación de press de banca
//
// La banca NO usa la pose del cuerpo. En videos reales de costado y de 3/4, Vision no detectó los hombros ni la
// cadera del atleta acostado (y con un ayudante en cuadro midió al ayudante), y los discos tapan las muñecas.
// En cambio, se siguen tres cosas que el atleta marca en un cuadro (`VNTrackObjectRequest`, en la capa de
// integración): el disco cercano, el disco lejano y la cadera. Esta capa solo recibe sus trayectorias.
//
// Calibración (nov. 2026): cuatro videos propios, uno por caso (pausa clara, tocar y subir, glúteo levantado y
// descenso a propósito), misma cámara y misma sesión. Los umbrales se eligieron mirando esos videos y variando las
// marcas unos 10 píxeles (de 1080): todavía falta validarlos con videos nuevos. La pausa es lo más sensible a cómo
// se marca: la misma repetición puede medir varias décimas más o menos.

/// Dónde estaba en un instante uno de los objetos seguidos.
/// Coordenadas normalizadas (0...1) de la imagen, con el origen ABAJO a la izquierda (como Vision).
nonisolated struct PosicionSeguida: Codable, Equatable, Sendable {
    let tiempo: TimeInterval
    let centroX: Double
    let centroY: Double
    let ancho: Double
    let alto: Double
    /// La que informa el seguidor (0...1). Que sea alta no garantiza que siga sobre el objeto.
    let confianza: Double

    var caja: CGRect { CGRect(x: centroX - ancho / 2, y: centroY - alto / 2, width: ancho, height: alto) }
}

/// Lo que se siguió en un video de banca.
nonisolated struct SeguimientoDeBanca: Codable, Equatable, Sendable {
    /// Diámetro del disco cercano tal como lo marcó el atleta, como fracción del ALTO de la imagen.
    /// Es la "regla" con la que se miden los movimientos verticales.
    let diametroDelDisco: Double
    /// El que marca la subida, la bajada y la pausa. Es el que mejor se ve.
    let discoCercano: [PosicionSeguida]
    /// Vacío si el atleta indicó que no se ve.
    var discoLejano: [PosicionSeguida] = []
    /// Vacío si el atleta indicó que no se ve.
    var cadera: [PosicionSeguida] = []
}

struct ParametrosDeBanca {
    /// Segundos que la barra tiene que estar quieta en el pecho. El reglamento no fija una duración (pide que quede
    /// quieta hasta la orden "Press"): este valor es el criterio de la app.
    var pausaMinima: TimeInterval = 1.0
    /// "Quieta" = se mueve menos que esta fracción del recorrido (el seguidor tiembla algo aun con la barra inmóvil).
    /// Con 0.025, marcar unos píxeles distinto cambiaba el veredicto de una pausa válida; desde 0.03, ya no.
    var toleranciaDeQuietud = 0.03
    /// La quietud solo cuenta cerca del punto más bajo: a menos de esta fracción del recorrido.
    var bandaDelFondo = 0.08
    /// Bajar más que esta fracción del recorrido durante la subida es un descenso.
    var caidaMaximaEnLaSubida = 0.05
    /// La subida se da por terminada al recuperar esta fracción del recorrido. Lo que baje después (acomodar la barra
    /// en el bloqueo, guardarla) ya no cuenta: por eso un descenso en el último 5% no se puede detectar.
    var finDeLaSubida = 0.95
    /// La cadera no puede subir más que esta fracción del diámetro del disco. En las pruebas, variando las marcas,
    /// sin despegar los glúteos se midió hasta 0.05 y despegándolos, desde 0.12.
    var subidaMaximaDeLaCadera = 0.07
    /// El disco lejano se ve chico y a veces tapado. Si su recorrido es menor que esta fracción del recorrido del
    /// cercano, no se le puede creer.
    var recorridoMinimoDelLejano = 0.25
    /// Con menos confianza que esta, la posición se descarta.
    var confianzaMinima = 0.25
    /// Hueco máximo sin posiciones para considerar que un objeto se siguió sin perderlo.
    var huecoMaximo: TimeInterval = 0.3
    var ventanaDeSuavizado: TimeInterval = 0.2
    /// La pausa se mide con una ventana más corta, para no redondear el momento en que la barra frena y arranca.
    var ventanaDeSuavizadoDeLaPausa: TimeInterval = 0.12
    /// Cuánto se mira, como máximo, después de terminar la subida (el bloqueo, antes de guardar la barra).
    var duracionMaximaDelBloqueoFinal: TimeInterval = 3
    /// La barra empieza a guardarse cuando se corre en horizontal más que esta fracción del ancho del disco.
    var desplazamientoParaGuardar = 0.17

    static let porDefecto = ParametrosDeBanca()
}

struct MedicionDePausa: Equatable {
    /// Mayor lapso seguido con la barra quieta cerca de su punto más bajo.
    let duracion: TimeInterval
    let inicio: TimeInterval
    let fin: TimeInterval
}

/// Cuánto bajó un disco mientras se empujaba la barra.
struct MedicionDeDescenso: Equatable {
    /// Mayor bajada desde el punto más alto alcanzado, como fracción del recorrido de ese disco.
    let caida: Double
    let tiempo: TimeInterval
}

struct MedicionDeCadera: Equatable {
    /// Mayor subida respecto del bloqueo inicial, como fracción del diámetro del disco.
    let subida: Double
    let tiempo: TimeInterval
}

/// El intento de banca evaluado, con las mediciones que justifican cada regla (nil = no se pudo medir).
struct EvaluacionDeBanca {
    let segmento: SegmentoDeIntento
    let validacion: ResultadoValidacion
    let pausa: MedicionDePausa?
    let descensoCercano: MedicionDeDescenso?
    let descensoLejano: MedicionDeDescenso?
    let cadera: MedicionDeCadera?
}

// MARK: - Curvas

/// Una serie (tiempo, valor) lista para medir.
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

    /// `true` si hay datos en todo el rango, sin huecos más largos que `huecoMaximo`.
    func cubre(_ rango: ClosedRange<TimeInterval>, huecoMaximo: TimeInterval) -> Bool {
        let dentro = indices(en: rango).map { tiempos[$0] }
        guard let primero = dentro.first, let ultimo = dentro.last else { return false }
        return primero - rango.lowerBound <= huecoMaximo
            && rango.upperBound - ultimo <= huecoMaximo
            && zip(dentro, dentro.dropFirst()).allSatisfy { $1 - $0 <= huecoMaximo }
    }

    /// Mediana de los valores del rango, o nil si no hay ninguno.
    func mediana(en rango: ClosedRange<TimeInterval>) -> Double? {
        let ordenados = indices(en: rango).map { valores[$0] }.sorted()
        return ordenados.isEmpty ? nil : ordenados[ordenados.count / 2]
    }
}

/// Altura del disco cercano en "diámetros de disco": la curva con la que se segmenta y la que muestra el gráfico.
func curvaDeLaBarra(_ seguimiento: SeguimientoDeBanca, parametros: ParametrosDeBanca = .porDefecto) -> [MuestraDeAltura] {
    guard seguimiento.diametroDelDisco > 0 else { return [] }
    return seguimiento.discoCercano
        .filter { $0.confianza >= parametros.confianzaMinima }
        .sorted { $0.tiempo < $1.tiempo }
        .map { MuestraDeAltura(timestamp: $0.tiempo, altura: $0.centroY / seguimiento.diametroDelDisco) }
}

// MARK: - Pausa en el pecho

/// El tramo más largo, cerca del fondo, en el que la barra se movió menos que la tolerancia.
///
/// No se cuenta el frenado: la barra tiene que estar quieta de verdad. No hace falta saber dónde está el pecho,
/// porque es un tope: la barra se detiene en su punto más bajo.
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

// MARK: - Descenso durante la subida

/// Mayor bajada desde el punto más alto alcanzado, dentro de la subida.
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

// MARK: - Evaluación

/// Busca la repetición en la curva del disco cercano y aplica las tres reglas.
///
/// - pausa en el pecho: solo con el disco cercano (en el fondo suele tapar al lejano, que queda "congelado");
/// - descenso al empujar: con los dos discos; alcanza con que baje uno;
/// - glúteos: la cadera contra su posición en el bloqueo inicial, desde ahí hasta antes de guardar la barra.
///   Lo que se mueva antes (acomodarse en el banco) no cuenta.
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

    // El fondo y el bloqueo inicial (el punto más alto antes del fondo).
    guard let indiceDelFondo = cercano.indices(en: intervalo).min(by: { cercano.valores[$0] < cercano.valores[$1] }) else {
        return .failure(.segmentacion(.datosInsuficientes))
    }
    let tiempoDelFondo = cercano.tiempos[indiceDelFondo]
    let fondo = cercano.valores[indiceDelFondo]
    let arriba = cercano.indices(en: intervalo.lowerBound...tiempoDelFondo).map { cercano.valores[$0] }.max() ?? fondo
    let recorrido = arriba - fondo
    guard recorrido > 0 else { return .failure(.segmentacion(.recorridoInsuficiente)) }

    // Pausa
    let pausa = medirQuietud(cercanoParaPausa, en: intervalo, fondo: fondo, recorrido: recorrido, parametros: parametros)

    // Subida: desde el último momento en el pecho hasta recuperar casi todo el recorrido.
    let despues = cercano.tiempos.indices.filter { cercano.tiempos[$0] >= tiempoDelFondo }
    let llegada = despues.first { cercano.valores[$0] >= fondo + parametros.finDeLaSubida * recorrido }
    let finDeLaSubida = llegada.map { cercano.tiempos[$0] } ?? tramo.fin
    let salida = despues.last { cercano.tiempos[$0] < finDeLaSubida && cercano.valores[$0] < fondo + 0.05 * recorrido }
    let subida = (salida.map { cercano.tiempos[$0] } ?? tiempoDelFondo)...finDeLaSubida

    let descensoCercano = cercano.cubre(subida, huecoMaximo: parametros.huecoMaximo)
        ? medirDescenso(cercano, en: subida, recorrido: recorrido) : nil

    // El disco lejano se mide contra su propio recorrido: por la perspectiva se mueve menos en la imagen.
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

    // Glúteos
    let finDelBloqueo = finDelBloqueoFinal(seguimiento, cercano: cercano, desde: finDeLaSubida, fondo: fondo, recorrido: recorrido, parametros: parametros)
    let cadera = medirCadera(seguimiento, desde: tramo.inicio, hasta: max(finDelBloqueo, tramo.fin), parametros: parametros)

    var reglas: [EvaluacionDeRegla] = []

    if let pausa {
        // Medio cuadro de margen para que un redondeo en los tiempos no cambie el veredicto.
        let cumple = pausa.duracion >= parametros.pausaMinima - 0.001
        reglas.append(EvaluacionDeRegla(.pausaEnPecho, cumple ? .cumple : .noCumple(.sinPausaEnPecho(tiempoReal: pausa.duracion))))
    } else {
        reglas.append(EvaluacionDeRegla(.pausaEnPecho, .noEvaluable))
    }

    // Un descenso en cualquier lado anula. Para decir que CUMPLE hay que haber visto los dos lados.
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

/// Hasta cuándo dura el bloqueo final: mientras la barra sigue arriba y no se corre hacia el soporte.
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
    // La posición de referencia se toma medio segundo después de llegar arriba, con la barra ya acomodada.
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

/// - Returns: la mayor subida medida y si se pudo seguir la cadera durante todo el intento (sin eso, que no haya
///   subido en lo que se vio no alcanza para decir que cumple).
private func medirCadera(
    _ seguimiento: SeguimientoDeBanca,
    desde inicio: TimeInterval,
    hasta fin: TimeInterval,
    parametros: ParametrosDeBanca
) -> (medicion: MedicionDeCadera?, completa: Bool) {
    let serie = Serie(seguimiento.cadera, parametros: parametros, ventana: parametros.ventanaDeSuavizado) { $0.centroY }
    // El bloqueo inicial: el medio segundo anterior a que la barra empiece a bajar (el tramo ya trae un margen).
    guard seguimiento.diametroDelDisco > 0, let base = serie.mediana(en: inicio...(inicio + 0.5)) else { return (nil, false) }
    let indices = serie.indices(en: inicio...fin)
    guard let masAlto = indices.max(by: { serie.valores[$0] < serie.valores[$1] }) else { return (nil, false) }
    let subida = max(serie.valores[masAlto] - base, 0) / seguimiento.diametroDelDisco
    return (
        MedicionDeCadera(subida: subida, tiempo: serie.tiempos[masAlto]),
        serie.cubre(inicio...fin, huecoMaximo: parametros.huecoMaximo)
    )
}
