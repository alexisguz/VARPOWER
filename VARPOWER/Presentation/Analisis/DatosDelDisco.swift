import Foundation

struct DatosDelDisco: Equatable {
    let recorrido: RecorridoDeLaBarra
    let velocidades: [MuestraDeVelocidad]
    let velocidad: VelocidadDelLevantamiento?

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

    func velocidad(en tiempo: TimeInterval, tolerancia: TimeInterval = 0.1) -> Double? {
        guard let mejor = velocidades.min(by: { abs($0.tiempo - tiempo) < abs($1.tiempo - tiempo) }),
              abs(mejor.tiempo - tiempo) <= tolerancia else { return nil }
        return mejor.velocidad
    }

    var resumen: String? {
        guard let velocidad else { return nil }
        let pico = ResumenDeVelocidad.texto(velocidad.pico)
        let tiempo = String(format: "%.2f s", velocidad.duracionConcentrica).replacingOccurrences(of: ".", with: ",")
        return "Velocidad media de la subida: \(ResumenDeVelocidad.texto(velocidad.mediaConcentrica)) (pico \(pico), \(tiempo) hasta el bloqueo)."
    }
}
