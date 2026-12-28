import CoreGraphics
import Foundation

nonisolated struct MuestraDeVelocidad: Equatable, Sendable {
    let tiempo: TimeInterval
    let velocidad: Double
}

nonisolated struct VelocidadDelLevantamiento: Equatable, Sendable {
    let mediaConcentrica: Double
    let pico: Double
    let duracionConcentrica: TimeInterval
    let recorrido: Double
    let inicio: TimeInterval
    let fin: TimeInterval
}

nonisolated struct ParametrosDeVelocidad: Sendable {
    var diametroDelDisco = 0.45
    var confianzaMinima = 0.25
    var ventanaDeSuavizado: TimeInterval = 0.1
    var ventanaDeLaPendiente: TimeInterval = 0.2
    var bandaDeInicio = 0.05
    var bandaDelBloqueo = 0.03
    var recorridoMinimoEnDiscos = 0.3
    var muestrasMinimas = 5

    static let porDefecto = ParametrosDeVelocidad()
}

enum MedidorDeVelocidad {

    private static func serie(_ posiciones: [PosicionSeguida], parametros: ParametrosDeVelocidad) -> (tiempos: [TimeInterval], alturas: [Double]) {
        var tiempos: [TimeInterval] = []
        var alturas: [Double] = []
        for posicion in posiciones.filter({ $0.confianza >= parametros.confianzaMinima }).sorted(by: { $0.tiempo < $1.tiempo }) {
            if let ultimo = tiempos.last, posicion.tiempo <= ultimo { continue }
            tiempos.append(posicion.tiempo)
            alturas.append(posicion.centroY)
        }
        return (tiempos, suavizarConMediana(alturas, tiempos: tiempos, ventana: parametros.ventanaDeSuavizado))
    }

    static func velocidades(
        _ posiciones: [PosicionSeguida],
        diametro: Double,
        parametros: ParametrosDeVelocidad = .porDefecto
    ) -> [MuestraDeVelocidad] {
        guard diametro > 0 else { return [] }
        let (tiempos, alturas) = serie(posiciones, parametros: parametros)
        guard tiempos.count >= parametros.muestrasMinimas else { return [] }
        let metrosPorUnidad = parametros.diametroDelDisco / diametro
        return pendientes(alturas, tiempos: tiempos, ventana: parametros.ventanaDeLaPendiente).enumerated().map { indice, pendiente in
            MuestraDeVelocidad(tiempo: tiempos[indice], velocidad: pendiente * metrosPorUnidad)
        }
    }

    static func medir(
        _ tipo: TipoLevantamiento,
        posiciones: [PosicionSeguida],
        diametro: Double,
        tramo: ClosedRange<TimeInterval>? = nil,
        parametros: ParametrosDeVelocidad = .porDefecto
    ) -> VelocidadDelLevantamiento? {
        guard diametro > 0 else { return nil }
        let completa = serie(posiciones, parametros: parametros)
        let indices = completa.tiempos.indices.filter { tramo?.contains(completa.tiempos[$0]) ?? true }
        guard indices.count >= parametros.muestrasMinimas else { return nil }
        let tiempos = indices.map { completa.tiempos[$0] }
        let curva = indices.map { completa.alturas[$0] }

        let indiceBajo: Int
        let indiceAlto: Int
        switch tipo {
        case .pesoMuerto:
            guard let alto = curva.indices.max(by: { curva[$0] < curva[$1] }),
                  let bajo = curva[...alto].indices.min(by: { curva[$0] < curva[$1] }) else { return nil }
            indiceAlto = alto
            indiceBajo = bajo
        case .sentadilla, .pressBanca:
            guard let bajo = elegirExtremoPorProminencia(curva)?.indice,
                  let alto = curva[bajo...].indices.max(by: { curva[$0] < curva[$1] }) else { return nil }
            indiceBajo = bajo
            indiceAlto = alto
        }

        let recorrido = curva[indiceAlto] - curva[indiceBajo]
        guard recorrido >= parametros.recorridoMinimoEnDiscos * diametro, indiceAlto > indiceBajo else { return nil }

        var inicio = indiceBajo
        while inicio < indiceAlto, curva[inicio + 1] <= curva[indiceBajo] + parametros.bandaDeInicio * recorrido { inicio += 1 }
        guard let fin = (inicio...indiceAlto).first(where: { curva[$0] >= curva[indiceAlto] - parametros.bandaDelBloqueo * recorrido }),
              fin > inicio, tiempos[fin] > tiempos[inicio] else { return nil }

        let metrosPorUnidad = parametros.diametroDelDisco / diametro
        let duracion = tiempos[fin] - tiempos[inicio]
        let subida = (curva[fin] - curva[inicio]) * metrosPorUnidad
        let enLaSubida = pendientes(curva, tiempos: tiempos, ventana: parametros.ventanaDeLaPendiente)[inicio...fin]
        let pico = (enLaSubida.max() ?? 0) * metrosPorUnidad
        return VelocidadDelLevantamiento(
            mediaConcentrica: subida / duracion,
            pico: max(pico, subida / duracion),
            duracionConcentrica: duracion,
            recorrido: subida,
            inicio: tiempos[inicio],
            fin: tiempos[fin]
        )
    }

    static func pendientes(_ valores: [Double], tiempos: [TimeInterval], ventana: TimeInterval) -> [Double] {
        let medio = ventana / 2
        return valores.indices.map { i in
            var desde = i
            while desde > 0, tiempos[i] - tiempos[desde - 1] <= medio { desde -= 1 }
            var hasta = i
            while hasta < valores.count - 1, tiempos[hasta + 1] - tiempos[i] <= medio { hasta += 1 }
            if hasta - desde < 2 {
                desde = max(i - 1, 0)
                hasta = min(i + 1, valores.count - 1)
            }
            let n = Double(hasta - desde + 1)
            guard n >= 2 else { return 0 }
            let tMedio = (desde...hasta).reduce(0.0) { $0 + tiempos[$1] } / n
            let vMedio = (desde...hasta).reduce(0.0) { $0 + valores[$1] } / n
            var covarianza = 0.0
            var varianza = 0.0
            for j in desde...hasta {
                covarianza += (tiempos[j] - tMedio) * (valores[j] - vMedio)
                varianza += (tiempos[j] - tMedio) * (tiempos[j] - tMedio)
            }
            return varianza > 0 ? covarianza / varianza : 0
        }
    }
}

struct RecorridoDeLaBarra: Equatable {
    struct Punto: Equatable {
        let tiempo: TimeInterval
        let ubicacion: CGPoint
    }

    let puntos: [Punto]

    init(_ posiciones: [PosicionSeguida], parametros: ParametrosDeVelocidad = .porDefecto) {
        let utiles = posiciones.filter { $0.confianza >= parametros.confianzaMinima }.sorted { $0.tiempo < $1.tiempo }
        let tiempos = utiles.map(\.tiempo)
        let x = suavizarConMediana(utiles.map(\.centroX), tiempos: tiempos, ventana: parametros.ventanaDeSuavizado)
        let y = suavizarConMediana(utiles.map(\.centroY), tiempos: tiempos, ventana: parametros.ventanaDeSuavizado)
        puntos = tiempos.indices.map { Punto(tiempo: tiempos[$0], ubicacion: CGPoint(x: x[$0], y: y[$0])) }
    }

    var estaVacio: Bool { puntos.isEmpty }

    func hasta(_ tiempo: TimeInterval) -> [Punto] {
        puntos.prefix { $0.tiempo <= tiempo }.map { $0 }
    }

    func cerca(de tiempo: TimeInterval, tolerancia: TimeInterval = 0.2) -> Punto? {
        guard let mejor = puntos.min(by: { abs($0.tiempo - tiempo) < abs($1.tiempo - tiempo) }),
              abs(mejor.tiempo - tiempo) <= tolerancia else { return nil }
        return mejor
    }
}
