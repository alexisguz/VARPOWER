import Foundation

/// Un video de la lista del inicio, con lo que se muestra de él. Sin SwiftUI para poder probarlo.
struct FilaDelHistorial: Identifiable, Equatable {
    let id: UUID
    /// nil mientras el video no tiene un análisis guardado.
    let tipo: TipoLevantamiento?
    let fecha: Date
    let pesoKg: Double?
    let veredicto: Veredicto?
    /// Velocidad media de la subida, en m/s. nil si no se marcó el disco al analizar.
    let velocidadMedia: Double?

    var estaAnalizado: Bool { veredicto != nil }

    var titulo: String { tipo?.nombre ?? "Video importado" }

    /// "80 kg" o "62,5 kg"; nil si no se cargó el peso.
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

    /// "80 kg · 0,29 m/s": lo que va debajo del título de la fila (sin la fecha). nil si no hay ninguno de los dos datos.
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

/// La lista del inicio: los videos del atleta, del más nuevo al más viejo, y los números de arriba.
struct ModeloDeInicio: Equatable {
    let filas: [FilaDelHistorial]

    init(filas: [FilaDelHistorial]) {
        self.filas = filas.sorted { $0.fecha > $1.fecha }
    }

    init(videos: [Video]) {
        self.init(filas: videos.map { FilaDelHistorial($0) })
    }

    /// nil = todos. Con un levantamiento elegido, los videos sin analizar no se muestran (no se sabe de cuál son).
    func filas(de filtro: TipoLevantamiento?) -> [FilaDelHistorial] {
        guard let filtro else { return filas }
        return filas.filter { $0.tipo == filtro }
    }

    /// Cuenta solo los videos analizados. Los incompletos suman a "intentos" pero no a válidos ni a nulos.
    func resumen(de filtro: TipoLevantamiento?) -> ResumenDelHistorial {
        filas(de: filtro).reduce(into: ResumenDelHistorial()) { resumen, fila in
            guard let veredicto = fila.veredicto else { return }
            resumen.intentos += 1
            if veredicto == .valido { resumen.validos += 1 }
            if veredicto == .nulo { resumen.nulos += 1 }
        }
    }
}

/// Los kilos que el atleta intentó levantar: cómo se leen de lo que escribe y cómo se muestran.
nonisolated enum PesoDelLevantamiento {
    static let maximo = 500.0

    /// Acepta coma o punto decimal. nil si no es un número entre 0 (sin incluir) y `maximo`.
    static func interpretar(_ texto: String) -> Double? {
        let limpio = texto.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let valor = Double(limpio), valor.isFinite, valor > 0, valor <= maximo else { return nil }
        return (valor * 100).rounded() / 100
    }

    /// El número solo, como se escribe en el campo: "80" o "62,5".
    static func textoEditable(_ kilos: Double) -> String {
        texto(kilos).replacingOccurrences(of: " kg", with: "")
    }

    static func texto(_ kilos: Double) -> String {
        let redondeado = (kilos * 100).rounded() / 100
        let cadena = redondeado == redondeado.rounded() ? String(Int(redondeado)) : String(redondeado)
        return cadena.replacingOccurrences(of: ".", with: ",") + " kg"
    }
}
