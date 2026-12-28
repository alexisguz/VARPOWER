import Foundation

func validar(_ tipo: TipoLevantamiento, secuencia: [Fotograma]) -> ResultadoValidacion {
    switch tipo {
    case .sentadilla:
        return validarSentadilla(secuencia)
    case .pressBanca:
        return ResultadoValidacion(reglas: [
            EvaluacionDeRegla(.pausaEnPecho, .noEvaluable),
            EvaluacionDeRegla(.descensoEnLaSubida, .noEvaluable),
            EvaluacionDeRegla(.gluteosEnBanco, .noEvaluable)
        ])
    case .pesoMuerto:
        return validarPesoMuerto(secuencia)
    }
}
