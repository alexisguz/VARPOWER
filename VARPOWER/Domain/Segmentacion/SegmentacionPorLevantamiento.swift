import CoreGraphics
import Foundation

/// Qué punto del cuerpo se sigue para segmentar cada levantamiento.
///
/// | Levantamiento | Punto | Forma del movimiento |
/// |---|---|---|
/// | Sentadilla | cadera | baja al fondo y sube |
/// | Press de banca | barra (muñecas) | baja al pecho y sube |
/// | Peso muerto | barra (muñecas) | sube al lockout y vuelve a bajar al piso |
///
/// En el peso muerto se sigue la barra y no la cadera: la barra vuelve al piso al mismo nivel con el que empezó,
/// mientras que la cadera termina a otra altura al bajar (los atletas la bajan distinto de como la subieron).
func curvaDeAltura(_ tipo: TipoLevantamiento, secuencia: [Fotograma]) -> (serie: [MuestraDeAltura], extremo: TipoDeExtremo)? {
    // Escala = mediana de la distancia hombro-cadera: más estable que la de un solo cuadro.
    let escalas = secuencia.compactMap { escalaCorporal($0) }.filter { $0 > 0 }.sorted()
    guard !escalas.isEmpty else { return nil }
    let escala = escalas[escalas.count / 2]

    let extremo: TipoDeExtremo
    let serie: [MuestraDeAltura]
    switch tipo {
    case .sentadilla:
        extremo = .minimo
        serie = secuencia.compactMap { fotograma in
            puntoBilateral(fotograma, izquierda: .caderaIzquierda, derecha: .caderaDerecha)
                .map { MuestraDeAltura(timestamp: fotograma.timestamp, altura: Double($0.y) / escala) }
        }
    case .pesoMuerto:
        extremo = .maximo
        serie = secuencia.compactMap { fotograma in
            puntoBarra(fotograma)
                .map { MuestraDeAltura(timestamp: fotograma.timestamp, altura: Double($0.y) / escala) }
        }
    case .pressBanca:
        extremo = .minimo
        serie = secuencia.compactMap { fotograma in
            puntoBarra(fotograma)
                .map { MuestraDeAltura(timestamp: fotograma.timestamp, altura: Double($0.y) / escala) }
        }
    }
    return (serie, extremo)
}

/// Encuentra el tramo del intento dentro de una secuencia de fotogramas.
func segmentar(
    _ tipo: TipoLevantamiento,
    secuencia: [Fotograma],
    rango: ClosedRange<TimeInterval>? = nil,
    parametros: ParametrosDeSegmentacion = .porDefecto
) -> Result<SegmentoDeIntento, ErrorDeSegmentacion> {
    guard let (serie, extremo) = curvaDeAltura(tipo, secuencia: secuencia) else {
        return .failure(.datosInsuficientes)
    }
    return segmentarIntento(serie, extremo: extremo, rango: rango, parametros: parametros)
}

/// Deja solo los fotogramas del segmento (extremos incluidos).
func recortar(_ secuencia: [Fotograma], a segmento: SegmentoDeIntento) -> [Fotograma] {
    secuencia.filter { $0.timestamp >= segmento.inicio && $0.timestamp <= segmento.fin }
}
