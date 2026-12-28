@testable import VARPOWER

extension ResultadoValidacion {
    static func conFaltas(_ violaciones: [ViolacionRegla]) -> ResultadoValidacion {
        ResultadoValidacion(reglas: violaciones.isEmpty
            ? [EvaluacionDeRegla(.profundidad, .cumple)]
            : violaciones.map { EvaluacionDeRegla(.profundidad, .noCumple($0)) })
    }
}
