import Foundation

/// Punto de entrada único del motor de reglas.
///
/// PRECONDICIÓN: `secuencia` ya representa exactamente UN intento (un solo
/// levantamiento), recortado de antemano por el usuario o por una etapa de
/// segmentación futura. Este motor no detecta dónde empieza ni dónde termina
/// el movimiento dentro de un video más largo — esa responsabilidad es de la
/// capa de captura (paso 2 del roadmap), no de este módulo.
func validar(_ tipo: TipoLevantamiento, secuencia: [Fotograma]) -> ResultadoValidacion {
    switch tipo {
    case .sentadilla:
        return validarSentadilla(secuencia)
    case .pressBanca:
        // La pose no alcanza para la banca (ver `ReglasBanca`): con solo fotogramas no se puede juzgar nada.
        return ResultadoValidacion(reglas: [
            EvaluacionDeRegla(.pausaEnPecho, .noEvaluable),
            EvaluacionDeRegla(.descensoEnLaSubida, .noEvaluable),
            EvaluacionDeRegla(.gluteosEnBanco, .noEvaluable)
        ])
    case .pesoMuerto:
        return validarPesoMuerto(secuencia)
    }
}
