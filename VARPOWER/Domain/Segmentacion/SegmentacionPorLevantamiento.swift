import CoreGraphics
import Foundation

func curvaDeAltura(_ tipo: TipoLevantamiento, secuencia: [Fotograma]) -> (serie: [MuestraDeAltura], extremo: TipoDeExtremo)? {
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
        return nil
    }
    return (serie, extremo)
}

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

func recortar(_ secuencia: [Fotograma], a segmento: SegmentoDeIntento) -> [Fotograma] {
    secuencia.filter { $0.timestamp >= segmento.inicio && $0.timestamp <= segmento.fin }
}
