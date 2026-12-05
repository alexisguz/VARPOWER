import Foundation

/// Todo lo que muestra la pantalla de resultado, armado a partir de lo guardado en Core Data.
/// Es un tipo sin SwiftUI para poder probarlo.
struct ModeloDeResultado: Equatable {
    struct Falta: Equatable, Identifiable {
        let violacion: ViolacionRegla
        let regla: ReglaIPF
        /// Instante del video original donde se ve la falta. nil = no se puede saber.
        var momento: TimeInterval?

        var id: String { regla.rawValue }
    }

    let tipo: TipoLevantamiento
    let fecha: Date
    let veredicto: Veredicto
    let faltas: [Falta]
    let sinEvaluar: [ReglaIPF]
    /// Vacío en los análisis sin detalle: no se da ninguna regla por cumplida por descarte.
    let cumplidas: [ReglaIPF]
    /// Cosas que conviene mirar en el video. No cambian el veredicto.
    let avisos: [String]
    /// Información sobre el análisis que no pide revisar nada.
    let notas: [String]
    /// El análisis se guardó antes de que existiera el detalle por regla.
    let sinDetalle: Bool
    /// La velocidad de la barra en la subida. nil si no se marcó el disco al analizar (o es un análisis anterior).
    let velocidad: ResumenDeVelocidad?

    /// - Parameter momentos: Instante de cada falta, si se pudo recalcular (ver `VideoDelResultado`).
    /// - Returns: nil si el intento guardado tiene un levantamiento que la app no conoce.
    init?(intento: Intento, momentos: [ReglaIPF: TimeInterval] = [:]) {
        guard let tipo = TipoLevantamiento(rawValue: intento.tipoLevantamiento) else { return nil }
        self.tipo = tipo
        fecha = intento.timestamp
        velocidad = ResumenDeVelocidad(intento: intento)

        let detalle = DetalleDelResultado(texto: intento.detalle)
        sinDetalle = detalle == nil

        // Core Data no ordena las relaciones: se ordenan como las evaluó el motor (o como se declaran las reglas).
        let orden = detalle?.reglas.map(\.regla) ?? ReglaIPF.allCases
        faltas = ViolacionMapper.violacionesDeDominio(intento.violaciones)
            .compactMap { violacion in
                violacion.regla.map { Falta(violacion: violacion, regla: $0, momento: momentos[$0]) }
            }
            .sorted { (orden.firstIndex(of: $0.regla) ?? orden.count) < (orden.firstIndex(of: $1.regla) ?? orden.count) }

        sinEvaluar = detalle?.reglas(en: .noEvaluable) ?? intento.noEvaluables
        cumplidas = detalle?.reglas(en: .cumple) ?? []

        if !faltas.isEmpty {
            veredicto = .nulo
        } else {
            veredicto = intento.esValido ? .valido : .incompleto
        }

        var avisos = detalle?.advertencias.map(\.descripcion) ?? []
        if let detalle, !detalle.ascensoCompleto {
            avisos.append("No se llegó a la posición inicial al terminar: puede que el video termine antes de tiempo.")
        }
        self.avisos = avisos

        if let repeticiones = detalle?.repeticionesDetectadas, repeticiones > 1 {
            notas = ["Se detectaron \(repeticiones) repeticiones; se analizó la de mayor recorrido."]
        } else {
            notas = []
        }
    }

    var titulo: String {
        switch veredicto {
        case .valido: return avisos.isEmpty ? "Válido" : "Válido, con puntos para revisar"
        case .nulo: return "Nulo"
        case .incompleto: return "Incompleto"
        }
    }

    var explicacion: String? {
        veredicto == .incompleto ? "No se detectaron faltas, pero no se puede confirmar que sea válido." : nil
    }

    var nombreDelIcono: String {
        switch veredicto {
        case .valido: return "checkmark.circle"
        case .nulo: return "xmark.circle"
        case .incompleto: return "questionmark.circle"
        }
    }

    enum Accion: Equatable {
        case verVideo
        case volverAAnalizar
    }

    /// Un solo botón principal: ver el video, salvo que haga falta analizar de nuevo para completar el resultado
    /// o que no haya ningún video analizado para mostrar.
    func accionPrincipal(hayVideoDelResultado: Bool) -> Accion {
        veredicto == .incompleto || !hayVideoDelResultado ? .volverAAnalizar : .verVideo
    }
}
