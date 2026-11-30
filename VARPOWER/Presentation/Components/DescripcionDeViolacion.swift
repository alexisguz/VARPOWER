import Foundation

extension ViolacionRegla {
    /// Explicación en español, con el valor medido, para mostrarle al atleta.
    var descripcion: String {
        switch self {
        case .datosInsuficientes:
            return "No se pudieron medir las articulaciones necesarias."
        case .profundidadInsuficiente(let deficit):
            return "Profundidad insuficiente: a la cadera le faltó bajar un \(Self.porcentaje(deficit)) de la distancia hombro-cadera para pasar la rodilla."
        case .reboteEnFondo:
            return "Rebote en el fondo: la cadera volvió a bajar después del punto más bajo."
        case .gluteosDespegados(let diferencia):
            return "Glúteos despegados del banco: la cadera subió un \(Self.porcentaje(diferencia)) del diámetro del disco."
        case .sinPausaEnPecho(let tiempo):
            // Truncado (no redondeado): 0.97 s no puede mostrarse como "1.0 s" cuando el mínimo es 1 s.
            return "Sin pausa suficiente en el pecho: la barra estuvo quieta \(String(format: "%.1f", (tiempo * 10 + 0.001).rounded(.down) / 10)) s."
        case .descensoEnLaSubida(let caida, let ladoLejano):
            let lado = ladoLejano ? "el disco más alejado de la cámara" : "el disco más cercano a la cámara"
            return "La barra bajó mientras empujabas: \(lado) descendió un \(Self.porcentaje(caida)) de su recorrido."
        case .bloqueoIncompleto(let angulo):
            return "Bloqueo incompleto: la rodilla llegó a \(String(format: "%.0f", angulo))° (se exige 170° o más)."
        case .barraSoltada:
            return "Soltaste la barra: las manos quedaron por encima de la cadera antes de que la barra volviera a la plataforma."
        }
    }

    private static func porcentaje(_ fraccion: Double) -> String {
        "\(Int((fraccion * 100).rounded()))%"
    }
}

extension AdvertenciaRegla {
    var descripcion: String {
        switch self {
        case .barraNoVolvioALaPlataforma(let diferencia):
            return "Revisar el final: las muñecas no volvieron a la altura que tenían con la barra en la plataforma (quedaron un \(Int((diferencia * 100).rounded()))% de la distancia hombro-cadera más arriba). Mirá en el video si la barra se soltó antes de apoyarla."
        }
    }
}

extension ReglaIPF {
    var nombre: String {
        switch self {
        case .profundidad: return "Profundidad"
        case .rebote: return "Sin rebote en el fondo"
        case .bloqueoDeRodillas: return "Bloqueo de rodillas"
        case .controlDeLaBarra: return "Control de la barra"
        case .pausaEnPecho: return "Pausa en el pecho"
        case .descensoEnLaSubida: return "Sin descenso al empujar"
        case .gluteosEnBanco: return "Glúteos en el banco"
        }
    }
}

extension ResultadoValidacion {
    /// Texto listo para un mensaje: veredicto, una línea por falta y, si no es válido, el estado del resto de las reglas.
    var resumen: String {
        let avisos = advertencias.map { "• \($0.descripcion)" }
        let sinEvaluar = reglasNoEvaluables.map { "• \($0.nombre): no evaluable (no se pudo medir en este video)." }
        let cumplidas = reglasCumplidas.map { "• \($0.nombre): cumple." }
        switch veredicto {
        case .valido:
            guard !avisos.isEmpty else { return "✅ Levantamiento válido." }
            return (["⚠️ Para revisar:"] + avisos).joined(separator: "\n")
        case .nulo:
            return (["❌ Levantamiento inválido:"] + violaciones.map { "• \($0.descripcion)" } + avisos + sinEvaluar + cumplidas)
                .joined(separator: "\n")
        case .incompleto:
            return (["❔ Análisis incompleto: no se detectaron faltas, pero no se puede confirmar que sea válido."]
                    + sinEvaluar + cumplidas + avisos).joined(separator: "\n")
        }
    }
}

extension ResultadoDelAnalisis {
    /// Veredicto más el tramo que se analizó y los avisos sobre el video.
    var resumen: String {
        var lineas = [validacion.resumen, ""]
        // Con recorte, los tiempos se cuentan desde el comienzo del fragmento, igual que en el visor.
        let fragmento = FragmentoDeVideo(rango: rango, duracionDelVideo: duracionDelVideo)
        lineas.append("Tramo analizado: \(Self.formatear(fragmento.relativo(segmento.inicio))) a \(Self.formatear(fragmento.relativo(segmento.fin))) (de \(Self.formatear(fragmento.duracion))\(rango == nil ? "" : " recortados")).")
        if segmento.repeticionesDetectadas > 1 {
            lineas.append("Se detectaron \(segmento.repeticionesDetectadas) repeticiones; se analizó la de mayor recorrido.")
        }
        if !segmento.ascensoCompleto {
            lineas.append("Ojo: no se llegó a la posición inicial al terminar; puede que el video termine antes de tiempo.")
        }
        return lineas.joined(separator: "\n")
    }

    private static func formatear(_ segundos: TimeInterval) -> String {
        String(format: "%.1f s", segundos)
    }
}

extension TipoLevantamiento {
    var nombre: String {
        switch self {
        case .sentadilla: return "Sentadilla"
        case .pressBanca: return "Press de banca"
        case .pesoMuerto: return "Peso muerto"
        }
    }

    static let todos: [TipoLevantamiento] = [.sentadilla, .pressBanca, .pesoMuerto]
}
