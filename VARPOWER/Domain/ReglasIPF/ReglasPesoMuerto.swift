import Foundation
import CoreGraphics

// MARK: - HU-004: Validación de peso muerto

func validarPesoMuerto(_ secuencia: [Fotograma]) -> ResultadoValidacion {
    // La suelta de la barra se busca antes, al segmentar (`evaluarIntento`): si llega hasta acá, no se soltó.
    // Sin muñecas no hay forma de saberlo.
    let seVieronLasMuñecas = secuencia.contains { puntoBarra($0) != nil }

    return ResultadoValidacion(
        reglas: [
            EvaluacionDeRegla(.bloqueoDeRodillas, verificacion: verificarBloqueoRodilla(secuencia)),
            EvaluacionDeRegla(.controlDeLaBarra, seVieronLasMuñecas ? .cumple : .noEvaluable)
        ],
        advertencias: [verificarRegresoALaPlataforma(secuencia)].compactMap { $0 }
    )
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

// MARK: - Control de la barra
//
// El reglamento IPF anula el intento por "no permitir que la barra vuelva a la plataforma sin mantener el control
// con ambas manos, es decir: soltando la barra de las palmas de la mano". NO habla de velocidad: bajar rápido con
// la barra agarrada es legal. (La versión anterior medía la velocidad de bajada y anulaba levantamientos válidos.)
//
// Vision no detecta la barra, así que solo se puede observar lo que hacen las muñecas:
//  1. Si suben POR ENCIMA de la cadera, es imposible que estén agarrando la barra → nulo (`detectarSueltaDeBarra`).
//  2. Si al final no volvieron a la altura que tenían con la barra en el piso → revisar (`verificarRegresoALaPlataforma`).
// Límite: una suelta a pocos centímetros del piso, o soltar la barra y dejar los brazos colgando, no se puede
// distinguir con la pose del cuerpo.

struct ParametrosDeSuelta {
    /// Se considera que el atleta está agarrando la barra en el piso si las muñecas están a menos de esta altura
    /// sobre los tobillos (escalas corporales)...
    var alturaMaximaDeAgarre = 1.0
    /// ...y al menos esto por debajo de la cadera...
    var distanciaMinimaBajoLaCadera = 0.5
    /// ...durante este tiempo seguido.
    var duracionMinimaDeAgarre: TimeInterval = 0.5
    /// Cuánto por encima de la cadera tienen que estar las muñecas. Calibrado con dos videos reales: en un
    /// levantamiento válido llegaron como máximo a -0.08 y al soltar la barra a +0.81.
    var alturaDeSuelta = 0.30
    /// Tiempo seguido por encima de ese umbral (descarta saltos de detección).
    var duracionMinimaDeSuelta: TimeInterval = 0.3
    /// Un hueco mayor sin mediciones corta lo "sostenido".
    var huecoMaximo: TimeInterval = 0.2
    var ventanaDeSuavizado: TimeInterval = 0.2

    static let porDefecto = ParametrosDeSuelta()
}

struct SueltaDeBarra: Equatable {
    /// Último instante en que el atleta estaba agarrando la barra en el piso.
    let tiempoDelAgarre: TimeInterval
    /// Comienzo del lapso con las muñecas por encima de la cadera.
    let tiempo: TimeInterval
    /// Máxima altura de las muñecas sobre la cadera durante ese lapso, en escalas corporales.
    let alturaSobreLaCadera: Double
}

/// Busca el momento en que el atleta soltó la barra: después de haberla agarrado en el piso, las muñecas pasan por
/// encima de la cadera SIN haber vuelto antes a la posición de agarre. Una vez que la barra volvió al piso, lo que
/// haga el atleta con las manos ya no cuenta (hasta que vuelva a agarrarla).
///
/// Necesita la secuencia completa o al menos desde el agarre. Quien la llama decide qué sueltas pertenecen al
/// intento (ver `evaluarIntento`).
func detectarSueltaDeBarra(_ secuencia: [Fotograma], parametros: ParametrosDeSuelta = .porDefecto) -> [SueltaDeBarra] {
    seguirLaBarra(secuencia, parametros: parametros).sueltas
}

/// Recorre la secuencia anotando cuándo hubo un agarre sostenido en el piso y cuándo una suelta.
func seguirLaBarra(
    _ secuencia: [Fotograma],
    parametros: ParametrosDeSuelta = .porDefecto
) -> (agarres: [TimeInterval], sueltas: [SueltaDeBarra]) {
    let escalas = secuencia.compactMap { escalaCorporal($0) }.filter { $0 > 0 }.sorted()
    guard !escalas.isEmpty else { return ([], []) }
    let escala = escalas[escalas.count / 2]

    var tiempos: [TimeInterval] = []
    var sobreTobillos: [Double] = []
    var sobreCadera: [Double] = []
    for fotograma in secuencia.sorted(by: { $0.timestamp < $1.timestamp }) {
        guard let barra = puntoBarra(fotograma),
              let cadera = puntoBilateral(fotograma, izquierda: .caderaIzquierda, derecha: .caderaDerecha),
              let tobillo = puntoBilateral(fotograma, izquierda: .tobilloIzquierdo, derecha: .tobilloDerecho) else { continue }
        tiempos.append(fotograma.timestamp)
        sobreTobillos.append(Double(barra.y - tobillo.y) / escala)
        sobreCadera.append(Double(barra.y - cadera.y) / escala)
    }
    sobreTobillos = suavizarConMediana(sobreTobillos, tiempos: tiempos, ventana: parametros.ventanaDeSuavizado)
    sobreCadera = suavizarConMediana(sobreCadera, tiempos: tiempos, ventana: parametros.ventanaDeSuavizado)

    var agarres: [TimeInterval] = []
    var sueltas: [SueltaDeBarra] = []
    var inicioDeAgarre: TimeInterval?
    var ultimoAgarre: TimeInterval? // no es nil = agarró la barra y todavía no pasó nada que lo cierre
    var inicioDeSuelta: TimeInterval?
    var alturaMaxima = 0.0
    var yaSeInformo = false
    var anterior: TimeInterval?

    for i in tiempos.indices {
        let t = tiempos[i]
        if let anterior, t - anterior > parametros.huecoMaximo {
            inicioDeAgarre = nil
            inicioDeSuelta = nil
        }
        anterior = t

        let enAgarre = sobreTobillos[i] < parametros.alturaMaximaDeAgarre
            && sobreCadera[i] < -parametros.distanciaMinimaBajoLaCadera
        if enAgarre {
            if inicioDeAgarre == nil { inicioDeAgarre = t }
            if t - inicioDeAgarre! >= parametros.duracionMinimaDeAgarre {
                ultimoAgarre = t
                agarres.append(t)
                yaSeInformo = false
            } else if ultimoAgarre != nil && !yaSeInformo {
                // Volvió al piso aunque sea un instante: lo que venga después no es una suelta de este agarre.
                ultimoAgarre = nil
            }
        } else {
            inicioDeAgarre = nil
        }

        guard let agarre = ultimoAgarre, sobreCadera[i] > parametros.alturaDeSuelta else {
            inicioDeSuelta = nil
            continue
        }
        if inicioDeSuelta == nil {
            inicioDeSuelta = t
            alturaMaxima = sobreCadera[i]
        }
        alturaMaxima = max(alturaMaxima, sobreCadera[i])
        if t - inicioDeSuelta! >= parametros.duracionMinimaDeSuelta {
            let suelta = SueltaDeBarra(tiempoDelAgarre: agarre, tiempo: inicioDeSuelta!, alturaSobreLaCadera: alturaMaxima)
            if yaSeInformo {
                sueltas[sueltas.count - 1] = suelta
            } else {
                sueltas.append(suelta)
                yaSeInformo = true
            }
        }
    }
    return (agarres, sueltas)
}

/// Compara la altura de las muñecas al principio del tramo (barra en la plataforma) con la más baja a la que
/// volvieron después del punto más alto. `secuencia` es un intento ya recortado.
/// No anula: si no volvieron, el intento queda marcado para revisar.
func verificarRegresoALaPlataforma(
    _ secuencia: [Fotograma],
    margen: Double = 0.35,
    ventanaInicial: TimeInterval = 0.2
) -> AdvertenciaRegla? {
    guard let (serie, _) = curvaDeAltura(.pesoMuerto, secuencia: secuencia), let primero = serie.first else { return nil }
    let alturas = suavizarConMediana(serie.map(\.altura), tiempos: serie.map(\.timestamp), ventana: 0.2)
    let iniciales = serie.indices.filter { serie[$0].timestamp <= primero.timestamp + ventanaInicial }.map { alturas[$0] }.sorted()
    guard !iniciales.isEmpty, let pico = alturas.indices.max(by: { alturas[$0] < alturas[$1] }),
          let final = alturas[pico...].min() else { return nil }
    let diferencia = final - iniciales[iniciales.count / 2]
    return diferencia > margen ? .barraNoVolvioALaPlataforma(diferencia: diferencia) : nil
}

/// Velocidad máxima de bajada de la barra después del punto más alto, en escalas corporales por segundo.
/// Es solo informativa: la velocidad no es motivo de nulo.
func velocidadMaximaDeBajada(_ secuencia: [Fotograma], ventanaDeSuavizado: TimeInterval = 0.2) -> Double? {
    guard let (serie, _) = curvaDeAltura(.pesoMuerto, secuencia: secuencia), serie.count >= 2 else { return nil }
    let tiempos = serie.map(\.timestamp)
    let alturas = suavizarConMediana(serie.map(\.altura), tiempos: tiempos, ventana: ventanaDeSuavizado)
    guard let pico = alturas.indices.max(by: { alturas[$0] < alturas[$1] }), pico + 1 < alturas.count else { return nil }
    var maxima = 0.0
    var j = pico
    // Se mide sobre ventanas de al menos 0.2 s para que el temblor de un cuadro no infle el valor.
    for i in (pico + 1)..<alturas.count {
        while j + 1 < i && tiempos[i] - tiempos[j + 1] >= 0.2 { j += 1 }
        let dt = tiempos[i] - tiempos[j]
        if dt >= 0.2 { maxima = max(maxima, (alturas[j] - alturas[i]) / dt) }
    }
    return maxima
}
