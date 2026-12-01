import Foundation

/// Los textos de la pantalla de resultado.
///
/// OJO: los consejos son un BORRADOR pendiente de que lo revisen el autor o su entrenador. No salen del reglamento.
extension ReglaIPF {
    /// Qué hacer en el próximo intento cuando no se cumplió la regla.
    var consejo: String {
        switch self {
        case .profundidad: return "Bajá hasta que la cadera quede por debajo de la rodilla."
        case .rebote: return "Desde el punto más bajo subí sin volver a bajar para tomar impulso."
        case .bloqueoDeRodillas: return "Terminá el levantamiento con las rodillas totalmente extendidas."
        case .controlDeLaBarra: return "Acompañá la barra con las dos manos hasta apoyarla en la plataforma."
        case .pausaEnPecho: return "Dejá la barra quieta sobre el pecho al menos un segundo antes de empujar."
        case .descensoEnLaSubida: return "Empujá sin que ninguno de los dos lados de la barra vuelva a bajar."
        case .gluteosEnBanco: return "Mantené los glúteos apoyados en el banco hasta terminar el empuje."
        }
    }

    /// Cómo grabar o preparar el video para que la regla se pueda medir.
    var comoMedirla: String {
        switch self {
        case .profundidad, .rebote:
            return "Grabá de costado, con la cámara fija y la cadera y las rodillas visibles todo el tiempo."
        case .bloqueoDeRodillas:
            return "Grabá de costado, con la cámara fija y la cadera, las rodillas y los tobillos visibles."
        case .controlDeLaBarra:
            return "Grabá con las manos y la cadera visibles hasta que la barra vuelva a la plataforma."
        case .pausaEnPecho:
            return "Grabá con la cámara fija y los discos visibles todo el tiempo, y marcalos con cuidado."
        case .descensoEnLaSubida:
            return "Los dos discos se tienen que ver durante todo el empuje. Marcá los dos al preparar el análisis."
        case .gluteosEnBanco:
            return "Grabá con la cadera visible todo el tiempo y marcala al preparar el análisis."
        }
    }
}

extension ViolacionRegla {
    /// Lo que se midió, sin repetir el nombre de la regla (que ya es el título de la tarjeta).
    var medicion: String {
        let texto = descripcion
        // Las descripciones con la forma "Nombre de la falta: lo medido." se quedan con lo medido.
        guard let separador = texto.range(of: ": ") else { return texto }
        let medido = texto[separador.upperBound...]
        return medido.prefix(1).uppercased() + medido.dropFirst()
    }
}
