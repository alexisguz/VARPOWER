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
    /// Mayor lapso, dentro del tramo, sin ninguna medición del punto que se sigue (la cadera o la barra).
    /// Si es largo, Vision perdió de vista al atleta durante el levantamiento (un disco o un rack que lo tapa) y
    /// lo que mida el motor no es confiable. Quien analiza decide qué hacer (ver `AnalizarVideoService`).
    var huecoMaximoDeLaSenal: TimeInterval = 0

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
    /// Fracción del recorrido que tiene que recuperar el atleta para considerar que terminó el movimiento (85%).
    /// La posición final nunca es idéntica a la inicial (la barra queda unos centímetros distinta), por eso no se pide 100%.
    var recuperacionCompleta = 0.85
    /// Por debajo de esta fracción (70%) el video termina antes de que el atleta complete el movimiento: se rechaza.
    /// Entre 70% y 85% se acepta, marcando el ascenso como parcial.
    var recuperacionMinima = 0.70
    /// Recorrido mínimo, en escalas corporales, para considerar que hubo un levantamiento.
    var recorridoMinimo = 0.15
    /// Hueco máximo (en segundos) sin mediciones del punto seguido dentro del tramo para dar el resultado por confiable.
    var huecoMaximoAceptable: TimeInterval = 0.5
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

    guard let extremo = elegirExtremoPorProminencia(curva) else { return .failure(.datosInsuficientes) }
    let indiceExtremo = extremo.indice
    let referencia = extremo.maximoIzquierdo
    let recorrido = referencia - curva[indiceExtremo]
    guard recorrido >= parametros.recorridoMinimo else { return .failure(.recorridoInsuficiente) }

    // ¿Cuánto del recorrido recuperó el atleta del lado derecho del extremo?
    let recuperado = (extremo.maximoDerecho - curva[indiceExtremo]) / recorrido
    guard recuperado >= parametros.recuperacionMinima else { return .failure(.ascensoIncompleto) }
    let ascensoCompleto = recuperado >= parametros.recuperacionCompleta

    // Inicio: el último cuadro antes del extremo que todavía está en la banda de reposo inicial.
    let banda = parametros.bandaDeReposo * recorrido
    var indiceInicio = indiceExtremo
    while indiceInicio > 0 && curva[indiceInicio] < referencia - banda { indiceInicio -= 1 }

    // Fin: el primer cuadro después del extremo que llega a la banda de reposo FINAL. Esa referencia es la
    // menos exigente entre la altura inicial y la más alta que alcanzó del lado derecho: así, si la barra
    // termina unos centímetros más abajo que donde empezó, el fin se encuentra igual.
    let referenciaFinal = min(referencia, extremo.maximoDerecho)
    var indiceFin = indiceExtremo
    while indiceFin < curva.count - 1 && curva[indiceFin] < referenciaFinal - banda { indiceFin += 1 }

    let inicio = max(tiempos[0], tiempos[indiceInicio] - parametros.margen)
    let fin = min(tiempos[tiempos.count - 1], tiempos[indiceFin] + parametros.margen)
    let enElTramo = tiempos.filter { $0 >= inicio && $0 <= fin }
    let hueco = zip(enElTramo, enElTramo.dropFirst()).map { $1 - $0 }.max() ?? 0

    return .success(SegmentoDeIntento(
        inicio: inicio,
        fin: fin,
        tiempoDelExtremo: tiempos[indiceExtremo],
        recorrido: recorrido,
        ascensoCompleto: ascensoCompleto,
        repeticionesDetectadas: contarRepeticiones(curva: curva, prominencias: extremo.prominencias),
        huecoMaximoDeLaSenal: hueco
    ))
}

// MARK: - Auxiliares

/// Elige el extremo (el fondo de la curva) por su PROMINENCIA y no por ser el punto más bajo de todo el video.
/// Prominencia = cuánto sube la curva a ambos lados del fondo antes de encontrar un punto más bajo (se toma el
/// menor de los dos lados). Un fondo "de verdad" está rodeado de subidas; el punto más bajo del video puede
/// estar en el borde (el atleta que camina hacia la barra, o que festeja al final) y entonces tiene prominencia 0.
/// Devuelve el índice del fondo y la altura de referencia (el punto más alto de su lado izquierdo).
struct ExtremoElegido {
    let indice: Int
    /// El punto más alto a la izquierda del fondo, antes de encontrar uno más bajo: la "posición inicial".
    let maximoIzquierdo: Double
    /// El punto más alto a la derecha del fondo, antes de encontrar uno más bajo: la "posición final".
    let maximoDerecho: Double
    /// Prominencia de cada cuadro (0 para los que no son fondo de nada).
    let prominencias: [Double]
}

func elegirExtremoPorProminencia(_ curva: [Double]) -> ExtremoElegido? {
    guard !curva.isEmpty else { return nil }
    var prominencias = [Double](repeating: 0, count: curva.count)
    var mejor: (indice: Int, izquierdo: Double, derecho: Double)?
    var mejorProminencia = -Double.infinity
    for i in curva.indices {
        var maximoIzquierdo = curva[i]
        var j = i - 1
        while j >= 0 && curva[j] >= curva[i] { maximoIzquierdo = max(maximoIzquierdo, curva[j]); j -= 1 }
        var maximoDerecho = curva[i]
        j = i + 1
        while j < curva.count && curva[j] >= curva[i] { maximoDerecho = max(maximoDerecho, curva[j]); j += 1 }
        let prominencia = min(maximoIzquierdo, maximoDerecho) - curva[i]
        prominencias[i] = prominencia
        if prominencia > mejorProminencia + 1e-12 {
            mejorProminencia = prominencia
            mejor = (i, maximoIzquierdo, maximoDerecho)
        }
    }
    return mejor.map { ExtremoElegido(indice: $0.indice, maximoIzquierdo: $0.izquierdo, maximoDerecho: $0.derecho, prominencias: prominencias) }
}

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

/// Cuenta las repeticiones: los fondos cuya prominencia es al menos el 60% de la del mejor. Un movimiento a
/// medias, o un "fondo" en el borde del video (el atleta que camina o festeja), no cuenta. Dos fondos son
/// repeticiones distintas solo si entre ellos la curva subió de verdad (al menos la mitad de la prominencia):
/// una micro-oscilación dentro del mismo fondo no es otra repetición.
func contarRepeticiones(curva: [Double], prominencias: [Double]) -> Int {
    guard let maxima = prominencias.max(), maxima > 0 else { return 1 }
    var repeticiones = 0
    var anterior: Int?
    for (i, prominencia) in prominencias.enumerated() where prominencia >= 0.6 * maxima {
        if let previo = anterior {
            let entre = curva[(previo + 1)...i]
            let subida = (entre.max() ?? curva[i]) - min(curva[previo], curva[i])
            if subida >= 0.5 * maxima { repeticiones += 1 }
        } else {
            repeticiones += 1
        }
        anterior = i
    }
    return max(repeticiones, 1)
}
