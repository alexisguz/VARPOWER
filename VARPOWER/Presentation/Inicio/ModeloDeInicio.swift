import Foundation

struct FilaDelHistorial: Identifiable, Equatable {
    let id: UUID
    let tipo: TipoLevantamiento?
    let fecha: Date
    let pesoKg: Double?
    let veredicto: Veredicto?
    let velocidadMedia: Double?

    var estaAnalizado: Bool { veredicto != nil }

    var titulo: String { tipo?.nombre ?? "Video importado" }

    var pesoTexto: String? { pesoKg.map(PesoDelLevantamiento.texto) }

    init(id: UUID, tipo: TipoLevantamiento?, fecha: Date, pesoKg: Double?, veredicto: Veredicto?, velocidadMedia: Double? = nil) {
        self.id = id
        self.tipo = tipo
        self.fecha = fecha
        self.pesoKg = pesoKg
        self.veredicto = veredicto
        self.velocidadMedia = velocidadMedia
    }

    init(_ video: Video) {
        let resultado = video.intento.flatMap { ModeloDeResultado(intento: $0) }
        self.init(
            id: video.id, tipo: resultado?.tipo, fecha: video.fechaCaptura, pesoKg: video.pesoEnKilos,
            veredicto: resultado?.veredicto, velocidadMedia: resultado?.velocidad?.mediaConcentrica
        )
    }

    var medidasTexto: String? {
        let partes = [pesoTexto, velocidadMedia.map(ResumenDeVelocidad.texto)].compactMap { $0 }
        return partes.isEmpty ? nil : partes.joined(separator: " · ")
    }
}

nonisolated struct ResumenDelHistorial: Equatable {
    var intentos = 0
    var validos = 0
    var nulos = 0
}

struct ModeloDeInicio: Equatable {
    let filas: [FilaDelHistorial]

    init(filas: [FilaDelHistorial]) {
        self.filas = filas.sorted { $0.fecha > $1.fecha }
    }

    init(videos: [Video]) {
        self.init(filas: videos.map { FilaDelHistorial($0) })
    }

    func filas(de filtro: TipoLevantamiento?) -> [FilaDelHistorial] {
        guard let filtro else { return filas }
        return filas.filter { $0.tipo == filtro }
    }

    func resumen(de filtro: TipoLevantamiento?) -> ResumenDelHistorial {
        filas(de: filtro).reduce(into: ResumenDelHistorial()) { resumen, fila in
            guard let veredicto = fila.veredicto else { return }
            resumen.intentos += 1
            if veredicto == .valido { resumen.validos += 1 }
            if veredicto == .nulo { resumen.nulos += 1 }
        }
    }
}

nonisolated enum PesoDelLevantamiento {
    static let maximo = 500.0

    static func interpretar(_ texto: String) -> Double? {
        let limpio = texto.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let valor = Double(limpio), valor.isFinite, valor > 0, valor <= maximo else { return nil }
        return (valor * 100).rounded() / 100
    }

    static func textoEditable(_ kilos: Double) -> String {
        texto(kilos).replacingOccurrences(of: " kg", with: "")
    }

    static func texto(_ kilos: Double) -> String {
        let redondeado = (kilos * 100).rounded() / 100
        let cadena = redondeado == redondeado.rounded() ? String(Int(redondeado)) : String(redondeado)
        return cadena.replacingOccurrences(of: ".", with: ",") + " kg"
    }
}
