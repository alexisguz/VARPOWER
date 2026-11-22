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
            return "Glúteos despegados del banco: la cadera se movió un \(Self.porcentaje(diferencia)) de la distancia hombro-cadera."
        case .sinPausaEnPecho(let tiempo):
            return "Sin pausa en el pecho: la barra estuvo quieta solo \(String(format: "%.1f", tiempo)) s."
        case .bloqueoIncompleto(let angulo):
            return "Bloqueo incompleto: la rodilla llegó a \(String(format: "%.0f", angulo))° (se exige 170° o más)."
        case .perdidaDeControl(let velocidad):
            return "Pérdida de control: la barra se movió a \(String(format: "%.1f", velocidad)) escalas por segundo al devolverla (límite 3.0)."
        }
    }

    private static func porcentaje(_ fraccion: Double) -> String {
        "\(Int((fraccion * 100).rounded()))%"
    }
}

extension ResultadoValidacion {
    /// Texto listo para un mensaje: veredicto y, si corresponde, una línea por violación.
    var resumen: String {
        guard !esValido else { return "✅ Levantamiento válido." }
        return (["❌ Levantamiento inválido:"] + violaciones.map { "• \($0.descripcion)" }).joined(separator: "\n")
    }
}

extension ResultadoDelAnalisis {
    /// Veredicto más el tramo que se analizó y los avisos sobre el video.
    var resumen: String {
        var lineas = [validacion.resumen, ""]
        lineas.append("Tramo analizado: \(Self.formatear(segmento.inicio)) a \(Self.formatear(segmento.fin)) (de \(Self.formatear(duracionDelVideo))).")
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
