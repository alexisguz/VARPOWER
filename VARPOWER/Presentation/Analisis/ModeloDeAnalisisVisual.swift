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

    var id: String { "\(tipo)-\(titulo)-\(tiempo)" }
}

/// Todo lo que necesita la pantalla de análisis visual, calculado a partir de las posiciones guardadas.
/// Es un tipo puro (sin SwiftUI ni AVFoundation) para poder probarlo con datos reales.
struct ModeloDeAnalisisVisual {
    let tipo: TipoLevantamiento
    let muestras: [MuestraDePose]
    let fotogramas: [Fotograma]
    /// Altura del punto que se sigue (cadera o barra), en escalas corporales: la curva del gráfico.
    let curva: [MuestraDeAltura]
    let segmento: Result<SegmentoDeIntento, ErrorDeSegmentacion>
    /// nil si no se pudo encontrar el intento.
    let validacion: ResultadoValidacion?
    let marcas: [MarcaDeAnalisis]
    /// Duración que abarca el gráfico (la del video, si se conoce).
    let duracion: TimeInterval

    init(extraccion: ExtraccionDePoses, tipo: TipoLevantamiento, duracionDelVideo: TimeInterval? = nil) {
        self.tipo = tipo
        self.muestras = extraccion.muestras.sorted { $0.timestamp < $1.timestamp }
        self.fotogramas = TraductorDePose.fotogramas(de: extraccion)
        self.curva = curvaDeAltura(tipo, secuencia: fotogramas)?.serie ?? []
        self.duracion = max(duracionDelVideo ?? 0, muestras.last?.timestamp ?? 0)

        let resultadoDeSegmentacion = segmentar(tipo, secuencia: fotogramas)
        self.segmento = resultadoDeSegmentacion
        if case .success(let tramo) = resultadoDeSegmentacion {
            let enElTramo = recortar(fotogramas, a: tramo)
            let reglas = validar(tipo, secuencia: enElTramo)
            self.validacion = reglas
            self.marcas = Self.calcularMarcas(tipo: tipo, tramo: tramo, reglas: reglas, enElTramo: enElTramo)
        } else {
            self.validacion = nil
            self.marcas = []
        }
    }

    // MARK: - Consultas

    var tramo: SegmentoDeIntento? {
        if case .success(let tramo) = segmento { return tramo }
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

    /// Rango de alturas de la curva, para escalar el gráfico (con un pequeño margen).
    var rangoDeAltura: ClosedRange<Double> {
        guard let minimo = curva.map(\.altura).min(), let maximo = curva.map(\.altura).max(), maximo > minimo else { return 0...1 }
        let margen = (maximo - minimo) * 0.08
        return (minimo - margen)...(maximo + margen)
    }

    /// Qué punto sigue la curva, para el rótulo del gráfico.
    var nombreDeLaCurva: String {
        tipo == .pressBanca ? "Altura de la barra" : "Altura de la cadera"
    }

    /// Texto con el veredicto y el tramo analizado, o la razón por la que no se pudo analizar.
    var resumen: String {
        switch segmento {
        case .success(let tramo):
            var lineas = [validacion?.resumen ?? ""]
            lineas.append("")
            lineas.append("Tramo analizado: \(Self.segundos(tramo.inicio)) a \(Self.segundos(tramo.fin)).")
            if tramo.repeticionesDetectadas > 1 {
                lineas.append("Se detectaron \(tramo.repeticionesDetectadas) repeticiones; se analizó la de mayor recorrido.")
            }
            if !tramo.ascensoCompleto {
                lineas.append("Ojo: no se llegó a la posición inicial al terminar.")
            }
            return lineas.joined(separator: "\n")
        case .failure(.datosInsuficientes):
            return ErrorDeAnalisis.datosInsuficientes.errorDescription ?? ""
        case .failure(.recorridoInsuficiente):
            return ErrorDeAnalisis.movimientoNoDetectado(tipo).errorDescription ?? ""
        case .failure(.ascensoIncompleto):
            return ErrorDeAnalisis.ascensoIncompleto.errorDescription ?? ""
        }
    }

    // MARK: - Marcas

    private static func calcularMarcas(tipo: TipoLevantamiento, tramo: SegmentoDeIntento, reglas: ResultadoValidacion, enElTramo: [Fotograma]) -> [MarcaDeAnalisis] {
        var marcas = [MarcaDeAnalisis(
            tipo: .extremo,
            tiempo: tramo.tiempoDelExtremo,
            titulo: tipo == .pesoMuerto ? "Lockout" : "Fondo"
        )]
        guard tipo == .sentadilla else { return marcas }

        if reglas.violaciones.contains(.reboteEnFondo), let medicion = medirReboteDeLaCadera(enElTramo) {
            marcas.append(MarcaDeAnalisis(tipo: .violacion, tiempo: medicion.tiempoDeLaCaida, titulo: "Rebote"))
        }
        if reglas.violaciones.contains(where: { if case .profundidadInsuficiente = $0 { return true } else { return false } }) {
            marcas.append(MarcaDeAnalisis(tipo: .violacion, tiempo: tramo.tiempoDelExtremo, titulo: "Profundidad insuficiente"))
        }
        return marcas
    }

    private static func segundos(_ valor: TimeInterval) -> String {
        String(format: "%.1f s", valor)
    }
}
