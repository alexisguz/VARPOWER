import Foundation

// MARK: - Tipos

/// Altura de un punto del cuerpo en un instante, dividida por la escala corporal del atleta
/// (distancia hombro-cadera). Con la altura relativa los umbrales no dependen de la distancia a la cámara.
/// Se usa el sistema de Vision: Y crece hacia ARRIBA.
struct MuestraDeAltura: Equatable {
    let timestamp: TimeInterval
    let altura: Double
}

/// Qué forma tiene el movimiento en la curva de altura.
enum TipoDeExtremo {
    /// El movimiento baja hasta un fondo y vuelve a subir (sentadilla: cadera; press de banca: barra).
    case minimo
    /// El movimiento sube hasta un pico y vuelve a bajar (peso muerto: cadera).
    case maximo
}

/// Tramo del video que contiene UN intento: desde que empieza el movimiento hasta que termina.
struct SegmentoDeIntento: Equatable {
    let inicio: TimeInterval
    let fin: TimeInterval
    /// Instante del fondo (o del pico) del movimiento.
    let tiempoDelExtremo: TimeInterval
    /// Recorrido del movimiento, en escalas corporales.
    let recorrido: Double
    /// `false` si el atleta no volvió del todo a la posición inicial (video cortado o lockout incompleto).
    let ascensoCompleto: Bool
    /// Cuántas repeticiones se vieron en el tramo analizado. El segmento corresponde a la de mayor recorrido.
    let repeticionesDetectadas: Int

    var duracion: TimeInterval { fin - inicio }
}

enum ErrorDeSegmentacion: Error, Equatable {
    /// Pocas muestras, o no se pudo medir la escala corporal.
    case datosInsuficientes
    /// El punto casi no se movió: no hay un levantamiento en el video.
    case recorridoInsuficiente
    /// El video termina antes de que el atleta complete la vuelta a la posición inicial.
    case ascensoIncompleto
}

/// Umbrales de la segmentación. Son estimaciones, a calibrar con video real.
struct ParametrosDeSegmentacion {
    /// Ventana (en segundos) del filtro de mediana que elimina el temblor y los cuadros con errores de Vision.
    var ventanaDeSuavizado: TimeInterval = 0.2
    /// Fracción del recorrido considerada "reposo" respecto de la posición inicial (5%).
    var bandaDeReposo = 0.05
    /// Si no se llega a la banda de reposo pero sí a recuperar el 85% del recorrido, se acepta como ascenso parcial.
    var umbralDeAscensoParcial = 0.15
    /// Recorrido mínimo, en escalas corporales, para considerar que hubo un levantamiento.
    var recorridoMinimo = 0.15
    /// Segundos que se agregan antes del inicio y después del fin, para no cortar justo sobre el movimiento.
    var margen: TimeInterval = 0.2
    var muestrasMinimas = 5

    static let porDefecto = ParametrosDeSegmentacion()
}

// MARK: - Segmentación

/// Encuentra el tramo de un intento en una curva de altura.
///
/// 1. Suaviza la curva (mediana móvil).
/// 2. Ubica el extremo: el punto más bajo (o más alto) de todo el tramo.
/// 3. Toma como referencia la posición inicial (antes del extremo) y mide el recorrido.
/// 4. **Inicio**: yendo hacia atrás desde el extremo, el último momento en que el punto seguía en la
///    banda de reposo de la posición inicial. Todo lo anterior (acomodarse, esperar) queda afuera.
/// 5. **Fin**: yendo hacia adelante, el primer momento en que vuelve a esa banda. Todo lo posterior
///    (dar un paso, soltar la barra) queda afuera.
///
/// - Parameter rango: Si se indica, solo se busca dentro de esos segundos (el recorte manual del atleta).
func segmentarIntento(
    _ serie: [MuestraDeAltura],
    extremo: TipoDeExtremo,
    rango: ClosedRange<TimeInterval>? = nil,
    parametros: ParametrosDeSegmentacion = .porDefecto
) -> Result<SegmentoDeIntento, ErrorDeSegmentacion> {
    var muestras = serie.sorted { $0.timestamp < $1.timestamp }
    if let rango { muestras = muestras.filter { rango.contains($0.timestamp) } }
    guard muestras.count >= parametros.muestrasMinimas else { return .failure(.datosInsuficientes) }

    // Se trabaja siempre buscando un MÍNIMO; para el máximo se invierte el signo de la curva.
    let signo: Double = extremo == .minimo ? 1 : -1
    let tiempos = muestras.map(\.timestamp)
    let curva = suavizarConMediana(muestras.map { $0.altura * signo }, tiempos: tiempos, ventana: parametros.ventanaDeSuavizado)

    guard let indiceExtremo = curva.indices.min(by: { curva[$0] < curva[$1] }) else {
        return .failure(.datosInsuficientes)
    }
    let referencia = curva[0...indiceExtremo].max() ?? curva[indiceExtremo]
    let recorrido = referencia - curva[indiceExtremo]
    guard recorrido >= parametros.recorridoMinimo else { return .failure(.recorridoInsuficiente) }

    let umbralDeReposo = referencia - parametros.bandaDeReposo * recorrido

    // Inicio: el último cuadro antes del extremo que todavía está en la banda de reposo inicial.
    var indiceInicio = indiceExtremo
    while indiceInicio > 0 && curva[indiceInicio] < umbralDeReposo { indiceInicio -= 1 }

    // Fin: el primer cuadro después del extremo que vuelve a la banda de reposo.
    var indiceFin = indiceExtremo
    var ascensoCompleto = true
    while indiceFin < curva.count && curva[indiceFin] < umbralDeReposo { indiceFin += 1 }
    if indiceFin == curva.count {
        // No llegó a la banda: se acepta si recuperó casi todo el recorrido, si no el video está cortado.
        let umbralParcial = referencia - parametros.umbralDeAscensoParcial * recorrido
        indiceFin = indiceExtremo
        while indiceFin < curva.count && curva[indiceFin] < umbralParcial { indiceFin += 1 }
        guard indiceFin < curva.count else { return .failure(.ascensoIncompleto) }
        ascensoCompleto = false
    }

    return .success(SegmentoDeIntento(
        inicio: max(tiempos[0], tiempos[indiceInicio] - parametros.margen),
        fin: min(tiempos[tiempos.count - 1], tiempos[indiceFin] + parametros.margen),
        tiempoDelExtremo: tiempos[indiceExtremo],
        recorrido: recorrido,
        ascensoCompleto: ascensoCompleto,
        repeticionesDetectadas: contarRepeticiones(curva)
    ))
}

// MARK: - Auxiliares

/// Mediana móvil centrada por TIEMPO (no por cantidad de cuadros, que varía con la frecuencia del video).
/// La mediana, a diferencia del promedio, ignora un cuadro suelto donde Vision ubicó mal el punto.
func suavizarConMediana(_ valores: [Double], tiempos: [TimeInterval], ventana: TimeInterval) -> [Double] {
    guard ventana > 0 else { return valores }
    let medio = ventana / 2
    return valores.indices.map { i in
        var desde = i
        while desde > 0 && tiempos[i] - tiempos[desde - 1] <= medio { desde -= 1 }
        var hasta = i
        while hasta < valores.count - 1 && tiempos[hasta + 1] - tiempos[i] <= medio { hasta += 1 }
        let ordenados = valores[desde...hasta].sorted()
        return ordenados[ordenados.count / 2]
    }
}

/// Cuenta las veces que el movimiento llega al fondo. Con histéresis (entra al 60% del recorrido, sale al 40%)
/// para que el temblor cerca del umbral no cuente dos veces. La curva está orientada a "buscar un mínimo".
func contarRepeticiones(_ curva: [Double]) -> Int {
    guard let techo = curva.max(), let piso = curva.min(), techo - piso > 0 else { return 1 }
    let recorrido = techo - piso
    let entrada = techo - 0.6 * recorrido
    let salida = techo - 0.4 * recorrido
    var repeticiones = 0
    var abajo = false
    for valor in curva {
        if !abajo && valor <= entrada {
            abajo = true
            repeticiones += 1
        } else if abajo && valor >= salida {
            abajo = false
        }
    }
    return max(repeticiones, 1)
}
