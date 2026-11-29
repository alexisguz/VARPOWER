@testable import VARPOWER

extension ResultadoValidacion {
    /// Un resultado armado a mano a partir de las faltas (sin faltas = una regla cumplida).
    static func conFaltas(_ violaciones: [ViolacionRegla]) -> ResultadoValidacion {
        ResultadoValidacion(reglas: violaciones.isEmpty
            ? [EvaluacionDeRegla(.profundidad, .cumple)]
            : violaciones.map { EvaluacionDeRegla(.profundidad, .noCumple($0)) })
    }
}
