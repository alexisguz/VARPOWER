import CoreGraphics
import Foundation

// MARK: - Velocidad de la barra
//
// La barra se sigue por el centro del disco que marca el atleta. Esa marca también da la ESCALA: un disco de
// competencia mide 450 mm de diámetro, así que (alto del disco en la imagen) = 0,45 m. Con eso, una distancia
// vertical medida en la imagen se pasa a metros. Solo se usa el eje vertical (la altura normalizada es una fracción
// del ALTO de la imagen), así que no hace falta saber en cuántos píxeles está grabado el video.
//
// Se asume cámara fija (trípode) y de costado: si el celular se mueve, la escala y la velocidad dejan de valer.

/// Cuánto vale un tramo del recorrido, en metros por segundo.
nonisolated struct MuestraDeVelocidad: Equatable, Sendable {
    let tiempo: TimeInterval
    /// Positiva = la barra sube.
    let velocidad: Double
}

/// La fase concéntrica de un levantamiento (la subida, de la posición más baja al bloqueo) medida en metros.
nonisolated struct VelocidadDelLevantamiento: Equatable, Sendable {
    /// Metros por segundo: lo que subió la barra dividido por el tiempo que tardó. Es la "velocidad media concéntrica".
    let mediaConcentrica: Double
    /// La mayor velocidad instantánea de la subida, en metros por segundo.
    let pico: Double
    let duracionConcentrica: TimeInterval
    /// Cuánto subió la barra, en metros.
    let recorrido: Double
    /// Instante (del video) en que arranca la subida y en que se llega al bloqueo.
    let inicio: TimeInterval
    let fin: TimeInterval
}

nonisolated struct ParametrosDeVelocidad: Sendable {
    /// Diámetro real de un disco de competencia, en metros.
    var diametroDelDisco = 0.45
    /// Con menos confianza que esta, la posición del seguidor se descarta.
    var confianzaMinima = 0.25
    /// Ventana de la mediana que quita los cuadros donde el seguidor se equivocó.
    var ventanaDeSuavizado: TimeInterval = 0.1
    /// Ventana sobre la que se ajusta una recta para calcular la velocidad en cada instante.
    var ventanaDeLaPendiente: TimeInterval = 0.2
    /// Mientras la barra no se separe de su punto más bajo más que esta fracción del recorrido, la subida no empezó
    /// (la pausa en el pecho, o el peso muerto que todavía no despegó).
    var bandaDeInicio = 0.05
    /// La subida termina al llegar a esta cercanía (fracción del recorrido) de lo más alto: el bloqueo.
    var bandaDelBloqueo = 0.03
    /// Recorrido mínimo para dar la medición por buena, en diámetros de disco. Menos que eso es ruido.
    var recorridoMinimoEnDiscos = 0.3
    var muestrasMinimas = 5

    static let porDefecto = ParametrosDeVelocidad()
}

enum MedidorDeVelocidad {

    /// Una serie (tiempo, altura del centro del disco) limpia: sin posiciones dudosas, en orden y sin tiempos repetidos.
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

    /// La velocidad vertical en cada instante, en metros por segundo (positiva = sube).
    /// - Parameter diametro: Diámetro del disco tal como lo marcó el atleta, como fracción del ALTO de la imagen.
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

    /// Mide la fase concéntrica del levantamiento.
    ///
    /// | Levantamiento | De dónde | Hasta dónde |
    /// |---|---|---|
    /// | Sentadilla, press de banca | el punto más bajo (fondo o pecho) | lo más alto después de eso |
    /// | Peso muerto | que la barra despega del piso | el bloqueo (lo más alto) |
    ///
    /// - Parameters:
    ///   - tramo: Segundos donde buscar el levantamiento (el tramo del intento). nil = toda la serie.
    ///   - diametro: Diámetro del disco marcado, como fracción del ALTO de la imagen.
    /// - Returns: nil si no se puede medir (pocas posiciones, o la barra casi no se movió).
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

        // Punto más bajo y punto más alto de la subida.
        let indiceBajo: Int
        let indiceAlto: Int
        switch tipo {
        case .pesoMuerto:
            // El bloqueo es lo más alto del tramo (que ya es el del intento); el piso, lo más bajo antes de él.
            guard let alto = curva.indices.max(by: { curva[$0] < curva[$1] }),
                  let bajo = curva[...alto].indices.min(by: { curva[$0] < curva[$1] }) else { return nil }
            indiceAlto = alto
            indiceBajo = bajo
        case .sentadilla, .pressBanca:
            // El fondo es el mínimo más prominente; el bloqueo, lo más alto después.
            guard let bajo = elegirExtremoPorProminencia(curva)?.indice,
                  let alto = curva[bajo...].indices.max(by: { curva[$0] < curva[$1] }) else { return nil }
            indiceBajo = bajo
            indiceAlto = alto
        }

        let recorrido = curva[indiceAlto] - curva[indiceBajo]
        guard recorrido >= parametros.recorridoMinimoEnDiscos * diametro, indiceAlto > indiceBajo else { return nil }

        // Inicio: el último cuadro (desde el punto más bajo) que sigue pegado a él. Con una pausa, es cuando termina.
        var inicio = indiceBajo
        while inicio < indiceAlto, curva[inicio + 1] <= curva[indiceBajo] + parametros.bandaDeInicio * recorrido { inicio += 1 }
        // Fin: el primer cuadro que llega a lo más alto (con una pequeña tolerancia: arriba la curva es casi plana).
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

    /// La pendiente (unidades por segundo) de la recta que mejor se ajusta a los valores dentro de ±ventana/2
    /// de cada instante. Mucho más estable que restar dos cuadros seguidos, que amplifica el temblor del seguidor.
    static func pendientes(_ valores: [Double], tiempos: [TimeInterval], ventana: TimeInterval) -> [Double] {
        let medio = ventana / 2
        return valores.indices.map { i in
            var desde = i
            while desde > 0, tiempos[i] - tiempos[desde - 1] <= medio { desde -= 1 }
            var hasta = i
            while hasta < valores.count - 1, tiempos[hasta + 1] - tiempos[i] <= medio { hasta += 1 }
            // Con muy pocos puntos (video de pocos cuadros por segundo) se toman al menos los vecinos.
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

/// El recorrido de la barra (el centro del disco) para dibujarlo sobre el video.
struct RecorridoDeLaBarra: Equatable {
    struct Punto: Equatable {
        let tiempo: TimeInterval
        /// Normalizado (0...1), origen ABAJO a la izquierda, como Vision.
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

    /// Lo recorrido hasta un instante (incluido).
    func hasta(_ tiempo: TimeInterval) -> [Punto] {
        puntos.prefix { $0.tiempo <= tiempo }.map { $0 }
    }

    /// El punto más cercano a un instante, si hay uno a menos de `tolerancia` segundos.
    func cerca(de tiempo: TimeInterval, tolerancia: TimeInterval = 0.2) -> Punto? {
        guard let mejor = puntos.min(by: { abs($0.tiempo - tiempo) < abs($1.tiempo - tiempo) }),
              abs(mejor.tiempo - tiempo) <= tolerancia else { return nil }
        return mejor
    }
}
