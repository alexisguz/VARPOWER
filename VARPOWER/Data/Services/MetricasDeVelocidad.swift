import Foundation

enum ClaveDeMetrica: String, CaseIterable {
    case velocidadMediaConcentrica = "velocidad_media_concentrica"
    case velocidadPico = "velocidad_pico"
    case tiempoConcentrico = "tiempo_concentrico"

    var unidad: String {
        switch self {
        case .velocidadMediaConcentrica, .velocidadPico: return "m/s"
        case .tiempoConcentrico: return "s"
        }
    }

    static func mediciones(de velocidad: VelocidadDelLevantamiento) -> [(clave: ClaveDeMetrica, valor: Double)] {
        [
            (.velocidadMediaConcentrica, velocidad.mediaConcentrica),
            (.velocidadPico, velocidad.pico),
            (.tiempoConcentrico, velocidad.duracionConcentrica)
        ]
    }
}

struct ResumenDeVelocidad: Equatable {
    let mediaConcentrica: Double
    let pico: Double?
    let duracionConcentrica: TimeInterval?

    init(mediaConcentrica: Double, pico: Double? = nil, duracionConcentrica: TimeInterval? = nil) {
        self.mediaConcentrica = mediaConcentrica
        self.pico = pico
        self.duracionConcentrica = duracionConcentrica
    }

    init?(intento: Intento) {
        let metricas = (intento.metricas as? Set<MetricaAnalisis>) ?? []
        func valor(_ clave: ClaveDeMetrica) -> Double? { metricas.first { $0.clave == clave.rawValue }?.valor }
        guard let media = valor(.velocidadMediaConcentrica) else { return nil }
        self.init(mediaConcentrica: media, pico: valor(.velocidadPico), duracionConcentrica: valor(.tiempoConcentrico))
    }

    static func texto(_ metrosPorSegundo: Double) -> String {
        String(format: "%.2f m/s", metrosPorSegundo).replacingOccurrences(of: ".", with: ",")
    }

    var textoDeLaMedia: String { Self.texto(mediaConcentrica) }
}
