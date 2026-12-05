import Foundation

/// Un momento destacado del video, para marcarlo sobre la curva.
struct MarcaDeAnalisis: Equatable, Identifiable {
    enum Tipo: Equatable {
        /// El fondo de la sentadilla/banca o el lockout del peso muerto.
        case extremo
        /// Una violación de las reglas con el momento en que ocurre.
        case violacion
    }

    let tipo: Tipo
    let tiempo: TimeInterval
    let titulo: String
    /// La regla que se incumple en ese momento (solo en las marcas de tipo `violacion`).
    var regla: ReglaIPF? = nil

    var id: String { "\(tipo)-\(titulo)-\(tiempo)" }
}

/// Lo que necesita `GraficoDeAnalisis` para dibujar la curva, venga de la pose o del seguimiento de banca.
protocol DatosDelGrafico {
    var curva: [MuestraDeAltura] { get }
    var tramo: SegmentoDeIntento? { get }
    var marcas: [MarcaDeAnalisis] { get }
    var duracion: TimeInterval { get }
    var nombreDeLaCurva: String { get }
    /// El recorte con el que se hizo el análisis: es lo único que se muestra. nil = todo el video.
    var rango: ClosedRange<TimeInterval>? { get }
}

extension DatosDelGrafico {
    /// Rango de alturas de la curva, para escalar el gráfico (con un pequeño margen).
    var rangoDeAltura: ClosedRange<Double> {
        guard let minimo = curva.map(\.altura).min(), let maximo = curva.map(\.altura).max(), maximo > minimo else { return 0...1 }
        let margen = (maximo - minimo) * 0.08
        return (minimo - margen)...(maximo + margen)
    }
}

/// Todo lo que necesita la pantalla de análisis visual, calculado a partir de las posiciones guardadas.
/// Es un tipo puro (sin SwiftUI ni AVFoundation) para poder probarlo con datos reales.
struct ModeloDeAnalisisVisual: DatosDelGrafico {
    let tipo: TipoLevantamiento
    let muestras: [MuestraDePose]
    let fotogramas: [Fotograma]
    /// Altura del punto que se sigue (cadera o barra), en escalas corporales: la curva del gráfico.
    let curva: [MuestraDeAltura]
    let evaluacion: Result<EvaluacionDeIntento, ErrorDeEvaluacion>
    /// Peso muerto: velocidad máxima de bajada (escalas por segundo). Solo informativa.
    let velocidadDeBajada: Double?
    /// nil si no se pudo evaluar el intento.
    let validacion: ResultadoValidacion?
    let marcas: [MarcaDeAnalisis]
    /// Duración del video completo, si se conoce.
    let duracion: TimeInterval
    let rango: ClosedRange<TimeInterval>?
    /// El lado del cuerpo (el que Vision ve mejor) sobre el que se miden los ángulos de cadera y rodilla.
    let lado: LadoDelCuerpo
    /// El recorrido de la barra y su velocidad. nil si no se marcó el disco (o no se pudo seguir).
    let disco: DatosDelDisco?

    /// - Parameter seguimientoDelDisco: Lo que se siguió del disco marcado, si se marcó.
    init(
        extraccion: ExtraccionDePoses,
        tipo: TipoLevantamiento,
        duracionDelVideo: TimeInterval? = nil,
        rango: ClosedRange<TimeInterval>? = nil,
        seguimientoDelDisco: SeguimientoDeBanca? = nil
    ) {
        self.tipo = tipo
        self.rango = rango
        self.muestras = extraccion.muestras.sorted { $0.timestamp < $1.timestamp }
        self.fotogramas = TraductorDePose.fotogramas(de: extraccion)
        self.lado = MedidorDeAngulos.ladoMasVisible(fotogramas)
        self.curva = curvaDeAltura(tipo, secuencia: fotogramas)?.serie ?? []
        self.duracion = max(duracionDelVideo ?? 0, muestras.last?.timestamp ?? 0)

        // Con el mismo rango que usó el análisis, para que nunca den veredictos distintos.
        let evaluacion = evaluarIntento(tipo, secuencia: fotogramas, rango: rango)
        self.evaluacion = evaluacion
        if case .success(let evaluado) = evaluacion {
            self.validacion = evaluado.validacion
            self.velocidadDeBajada = tipo == .pesoMuerto && evaluado.suelta == nil
                ? velocidadMaximaDeBajada(recortar(fotogramas, a: evaluado.segmento)) : nil
            self.marcas = Self.calcularMarcas(tipo: tipo, evaluacion: evaluado, enElTramo: recortar(fotogramas, a: evaluado.segmento))
            // Con la misma medición que se guardó: si la barra se soltó, no hubo velocidad que guardar.
            self.disco = evaluado.suelta == nil
                ? seguimientoDelDisco.flatMap { DatosDelDisco(seguimiento: $0, tipo: tipo, tramo: evaluado.segmento) } : nil
        } else {
            self.validacion = nil
            self.velocidadDeBajada = nil
            self.marcas = []
            self.disco = seguimientoDelDisco.flatMap { DatosDelDisco(seguimiento: $0, tipo: tipo, tramo: nil) }
        }
    }

    /// Los ángulos de cadera y rodilla de todo el video. Hay que pasarle la proporción del video (ancho / alto):
    /// sin ella los ángulos salen deformados.
    func angulos(aspecto: Double) -> SerieDeAngulos {
        MedidorDeAngulos.serie(fotogramas, lado: lado, aspecto: aspecto)
    }

    // MARK: - Consultas

    var tramo: SegmentoDeIntento? {
        if case .success(let evaluado) = evaluacion { return evaluado.segmento }
        return nil
    }

    func estaEnElTramo(_ tiempo: TimeInterval) -> Bool {
        guard let tramo else { return false }
        return tiempo >= tramo.inicio && tiempo <= tramo.fin
    }

    /// La muestra más cercana a un instante, o nil si no hay ninguna a menos de `tolerancia` segundos
    /// (cuando el atleta no fue detectado no hay esqueleto que dibujar).
    func muestra(cercaDe tiempo: TimeInterval, tolerancia: TimeInterval = 0.2) -> MuestraDePose? {
        guard !muestras.isEmpty else { return nil }
        var desde = 0
        var hasta = muestras.count - 1
        while desde < hasta {
            let medio = (desde + hasta) / 2
            if muestras[medio].timestamp < tiempo { desde = medio + 1 } else { hasta = medio }
        }
        // `desde` es la primera muestra con timestamp >= tiempo; la anterior también es candidata.
        let candidatas = [desde - 1, desde].filter { muestras.indices.contains($0) }
        guard let mejor = candidatas.min(by: { abs(muestras[$0].timestamp - tiempo) < abs(muestras[$1].timestamp - tiempo) }),
              abs(muestras[mejor].timestamp - tiempo) <= tolerancia else { return nil }
        return muestras[mejor]
    }

    /// Qué punto sigue la curva, para el rótulo del gráfico.
    var nombreDeLaCurva: String {
        tipo == .sentadilla ? "Altura de la cadera" : "Altura de la barra"
    }

    /// Texto con el veredicto y el tramo analizado, o la razón por la que no se pudo analizar.
    var resumen: String {
        switch evaluacion {
        case .success(let evaluado):
            let tramo = evaluado.segmento
            var lineas = [evaluado.validacion.resumen]
            lineas.append("")
            let fragmento = FragmentoDeVideo(rango: rango, duracionDelVideo: duracion)
            lineas.append("Tramo analizado: \(Self.segundos(fragmento.relativo(tramo.inicio))) a \(Self.segundos(fragmento.relativo(tramo.fin))).")
            if tramo.repeticionesDetectadas > 1 {
                lineas.append("Se detectaron \(tramo.repeticionesDetectadas) repeticiones; se analizó la de mayor recorrido.")
            }
            if !tramo.ascensoCompleto {
                lineas.append("Ojo: no se llegó a la posición inicial al terminar.")
            }
            if let velocidadDeBajada {
                lineas.append("Velocidad máxima de bajada: \(String(format: "%.1f", velocidadDeBajada)) escalas por segundo (dato informativo, no anula).")
            }
            if let resumenDelDisco = disco?.resumen { lineas.append(resumenDelDisco) }
            return lineas.joined(separator: "\n")
        case .failure(.segmentacion(.datosInsuficientes)):
            return ErrorDeAnalisis.datosInsuficientes.errorDescription ?? ""
        case .failure(.segmentacion(.recorridoInsuficiente)):
            return ErrorDeAnalisis.movimientoNoDetectado(tipo).errorDescription ?? ""
        case .failure(.segmentacion(.ascensoIncompleto)):
            return ErrorDeAnalisis.ascensoIncompleto.errorDescription ?? ""
        case .failure(.senalInterrumpida):
            return ErrorDeAnalisis.senalInterrumpida(tipo).errorDescription ?? ""
        }
    }

    // MARK: - Marcas

    private static func calcularMarcas(tipo: TipoLevantamiento, evaluacion: EvaluacionDeIntento, enElTramo: [Fotograma]) -> [MarcaDeAnalisis] {
        let tramo = evaluacion.segmento
        let reglas = evaluacion.validacion
        if let suelta = evaluacion.suelta {
            return [MarcaDeAnalisis(tipo: .violacion, tiempo: suelta.tiempo, titulo: "Barra soltada", regla: .controlDeLaBarra)]
        }
        var marcas = [MarcaDeAnalisis(
            tipo: .extremo,
            tiempo: tramo.tiempoDelExtremo,
            titulo: tipo == .pesoMuerto ? "Lockout" : "Fondo"
        )]
        guard tipo == .sentadilla else { return marcas }

        if reglas.violaciones.contains(.reboteEnFondo), let medicion = medirReboteDeLaCadera(enElTramo) {
            marcas.append(MarcaDeAnalisis(tipo: .violacion, tiempo: medicion.tiempoDeLaCaida, titulo: "Rebote", regla: .rebote))
        }
        if reglas.violaciones.contains(where: { if case .profundidadInsuficiente = $0 { return true } else { return false } }) {
            marcas.append(MarcaDeAnalisis(tipo: .violacion, tiempo: tramo.tiempoDelExtremo, titulo: "Profundidad insuficiente", regla: .profundidad))
        }
        return marcas
    }

    private static func segundos(_ valor: TimeInterval) -> String {
        String(format: "%.1f s", valor)
    }
}
