import Foundation

struct ModeloDeResultado: Equatable {
    struct Falta: Equatable, Identifiable {
        let violacion: ViolacionRegla
        let regla: ReglaIPF
        var momento: TimeInterval?

        var id: String { regla.rawValue }
    }

    let tipo: TipoLevantamiento
    let fecha: Date
    let veredicto: Veredicto
    let faltas: [Falta]
    let sinEvaluar: [ReglaIPF]
    let cumplidas: [ReglaIPF]
    let avisos: [String]
    let notas: [String]
    let sinDetalle: Bool
    let velocidad: ResumenDeVelocidad?

    init?(intento: Intento, momentos: [ReglaIPF: TimeInterval] = [:]) {
        guard let tipo = TipoLevantamiento(rawValue: intento.tipoLevantamiento) else { return nil }
        self.tipo = tipo
        fecha = intento.timestamp
        velocidad = ResumenDeVelocidad(intento: intento)

        let detalle = DetalleDelResultado(texto: intento.detalle)
        sinDetalle = detalle == nil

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

    func accionPrincipal(hayVideoDelResultado: Bool) -> Accion {
        veredicto == .incompleto || !hayVideoDelResultado ? .volverAAnalizar : .verVideo
    }
}
