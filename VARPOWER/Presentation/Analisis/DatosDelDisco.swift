import Foundation

/// Lo que se dibuja y se muestra a partir del disco que se siguió: el recorrido de la barra y su velocidad.
/// Es un tipo puro (sin SwiftUI) para poder probarlo con datos reales.
struct DatosDelDisco: Equatable {
    let recorrido: RecorridoDeLaBarra
    /// La velocidad en cada instante, para mostrarla mientras se reproduce el video.
    let velocidades: [MuestraDeVelocidad]
    /// La subida medida; nil si no se pudo medir.
    let velocidad: VelocidadDelLevantamiento?

    /// - Parameter tramo: El tramo del intento (el mismo con que se guardó la velocidad, para que den lo mismo).
    init?(seguimiento: SeguimientoDeBanca, tipo: TipoLevantamiento, tramo: SegmentoDeIntento?) {
        let recorrido = RecorridoDeLaBarra(seguimiento.discoCercano)
        guard !recorrido.estaVacio else { return nil }
        self.recorrido = recorrido
        velocidades = MedidorDeVelocidad.velocidades(seguimiento.discoCercano, diametro: seguimiento.diametroDelDisco)
        velocidad = MedidorDeVelocidad.medir(
            tipo,
            posiciones: seguimiento.discoCercano,
            diametro: seguimiento.diametroDelDisco,
            tramo: tramo.map { $0.inicio...$0.fin }
        )
    }

    /// La velocidad en un instante (m/s, positiva = sube), o nil si no hay medición a menos de `tolerancia` segundos.
    func velocidad(en tiempo: TimeInterval, tolerancia: TimeInterval = 0.1) -> Double? {
        guard let mejor = velocidades.min(by: { abs($0.tiempo - tiempo) < abs($1.tiempo - tiempo) }),
              abs(mejor.tiempo - tiempo) <= tolerancia else { return nil }
        return mejor.velocidad
    }

    /// Una línea para el resumen del análisis; nil si no hay velocidad medida.
    var resumen: String? {
        guard let velocidad else { return nil }
        let pico = ResumenDeVelocidad.texto(velocidad.pico)
        let tiempo = String(format: "%.2f s", velocidad.duracionConcentrica).replacingOccurrences(of: ".", with: ",")
        return "Velocidad media de la subida: \(ResumenDeVelocidad.texto(velocidad.mediaConcentrica)) (pico \(pico), \(tiempo) hasta el bloqueo)."
    }
}
