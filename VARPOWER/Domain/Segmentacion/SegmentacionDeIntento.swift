import Foundation

struct MuestraDeAltura: Equatable {
    let timestamp: TimeInterval
    let altura: Double
}

enum TipoDeExtremo {
    case minimo
    case maximo
}

struct SegmentoDeIntento: Equatable {
    let inicio: TimeInterval
    let fin: TimeInterval
    let tiempoDelExtremo: TimeInterval
    let recorrido: Double
    let ascensoCompleto: Bool
    let repeticionesDetectadas: Int
    var huecoMaximoDeLaSenal: TimeInterval = 0

    var duracion: TimeInterval { fin - inicio }
}

enum ErrorDeSegmentacion: Error, Equatable {
    case datosInsuficientes
    case recorridoInsuficiente
    case ascensoIncompleto
}

struct ParametrosDeSegmentacion {
    var ventanaDeSuavizado: TimeInterval = 0.2
    var bandaDeReposo = 0.05
    var recuperacionCompleta = 0.85
    var recuperacionMinima = 0.70
    var recorridoMinimo = 0.15
    var huecoMaximoAceptable: TimeInterval = 0.5
    var margen: TimeInterval = 0.2
    var muestrasMinimas = 5

    static let porDefecto = ParametrosDeSegmentacion()
}

func segmentarIntento(
    _ serie: [MuestraDeAltura],
    extremo: TipoDeExtremo,
    rango: ClosedRange<TimeInterval>? = nil,
    parametros: ParametrosDeSegmentacion = .porDefecto
) -> Result<SegmentoDeIntento, ErrorDeSegmentacion> {
    var muestras = serie.sorted { $0.timestamp < $1.timestamp }
    if let rango { muestras = muestras.filter { rango.contains($0.timestamp) } }
    guard muestras.count >= parametros.muestrasMinimas else { return .failure(.datosInsuficientes) }

    let signo: Double = extremo == .minimo ? 1 : -1
    let tiempos = muestras.map(\.timestamp)
    let curva = suavizarConMediana(muestras.map { $0.altura * signo }, tiempos: tiempos, ventana: parametros.ventanaDeSuavizado)

    guard let extremo = elegirExtremoPorProminencia(curva) else { return .failure(.datosInsuficientes) }
    let indiceExtremo = extremo.indice
    let referencia = extremo.maximoIzquierdo
    let recorrido = referencia - curva[indiceExtremo]
    guard recorrido >= parametros.recorridoMinimo else { return .failure(.recorridoInsuficiente) }

    let recuperado = (extremo.maximoDerecho - curva[indiceExtremo]) / recorrido
    guard recuperado >= parametros.recuperacionMinima else { return .failure(.ascensoIncompleto) }
    let ascensoCompleto = recuperado >= parametros.recuperacionCompleta

    let banda = parametros.bandaDeReposo * recorrido
    var indiceInicio = indiceExtremo
    while indiceInicio > 0 && curva[indiceInicio] < referencia - banda { indiceInicio -= 1 }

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

struct ExtremoElegido {
    let indice: Int
    let maximoIzquierdo: Double
    let maximoDerecho: Double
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
