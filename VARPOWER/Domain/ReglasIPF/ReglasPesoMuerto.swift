import Foundation
import CoreGraphics

func validarPesoMuerto(_ secuencia: [Fotograma]) -> ResultadoValidacion {
    let seVieronLasMuñecas = secuencia.contains { puntoBarra($0) != nil }

    return ResultadoValidacion(
        reglas: [
            EvaluacionDeRegla(.bloqueoDeRodillas, verificacion: verificarBloqueoRodilla(secuencia)),
            EvaluacionDeRegla(.controlDeLaBarra, seVieronLasMuñecas ? .cumple : .noEvaluable)
        ],
        advertencias: [verificarRegresoALaPlataforma(secuencia)].compactMap { $0 }
    )
}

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

struct ParametrosDeSuelta {
    var alturaMaximaDeAgarre = 1.0
    var distanciaMinimaBajoLaCadera = 0.5
    var duracionMinimaDeAgarre: TimeInterval = 0.5
    var alturaDeSuelta = 0.30
    var duracionMinimaDeSuelta: TimeInterval = 0.3
    var huecoMaximo: TimeInterval = 0.2
    var ventanaDeSuavizado: TimeInterval = 0.2

    static let porDefecto = ParametrosDeSuelta()
}

struct SueltaDeBarra: Equatable {
    let tiempoDelAgarre: TimeInterval
    let tiempo: TimeInterval
    let alturaSobreLaCadera: Double
}

func detectarSueltaDeBarra(_ secuencia: [Fotograma], parametros: ParametrosDeSuelta = .porDefecto) -> [SueltaDeBarra] {
    seguirLaBarra(secuencia, parametros: parametros).sueltas
}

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
    var ultimoAgarre: TimeInterval?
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

func velocidadMaximaDeBajada(_ secuencia: [Fotograma], ventanaDeSuavizado: TimeInterval = 0.2) -> Double? {
    guard let (serie, _) = curvaDeAltura(.pesoMuerto, secuencia: secuencia), serie.count >= 2 else { return nil }
    let tiempos = serie.map(\.timestamp)
    let alturas = suavizarConMediana(serie.map(\.altura), tiempos: tiempos, ventana: ventanaDeSuavizado)
    guard let pico = alturas.indices.max(by: { alturas[$0] < alturas[$1] }), pico + 1 < alturas.count else { return nil }
    var maxima = 0.0
    var j = pico
    for i in (pico + 1)..<alturas.count {
        while j + 1 < i && tiempos[i] - tiempos[j + 1] >= 0.2 { j += 1 }
        let dt = tiempos[i] - tiempos[j]
        if dt >= 0.2 { maxima = max(maxima, (alturas[j] - alturas[i]) / dt) }
    }
    return maxima
}
