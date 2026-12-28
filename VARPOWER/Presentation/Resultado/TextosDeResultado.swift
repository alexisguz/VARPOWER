import Foundation

extension ReglaIPF {
    var consejo: String {
        switch self {
        case .profundidad: return "Bajá hasta que el pliegue de la cadera quede por debajo de la parte superior de la rodilla."
        case .rebote: return "Controlá el fondo y subí en un solo movimiento continuo, sin rebotar ni volver a bajar durante la subida."
        case .bloqueoDeRodillas: return "Terminá el levantamiento con las rodillas totalmente extendidas."
        case .controlDeLaBarra: return "No sueltes la barra: bajala con control, con las dos manos, hasta apoyarla en la plataforma."
        case .pausaEnPecho: return "Dejá la barra quieta sobre el pecho y esperá la orden del juez antes de empujar. En la app, mantenela quieta al menos un segundo."
        case .descensoEnLaSubida: return "Empujá sin que ninguno de los dos lados de la barra vuelva a bajar."
        case .gluteosEnBanco: return "Mantené cabeza, hombros y glúteos apoyados en el banco hasta terminar el empuje."
        }
    }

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
    var medicion: String {
        let texto = descripcion
        guard let separador = texto.range(of: ": ") else { return texto }
        let medido = texto[separador.upperBound...]
        return medido.prefix(1).uppercased() + medido.dropFirst()
    }
}
