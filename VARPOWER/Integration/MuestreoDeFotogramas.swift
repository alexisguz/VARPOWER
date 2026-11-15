import Foundation

/// Decide qué cuadros del video se analizan, para no pasar por Vision los 60 cuadros por segundo
/// de un video 4K cuando para las reglas alcanza con 30 (o menos).
///
/// Se muestrea por TIEMPO y no "uno de cada N cuadros", porque los videos de iPhone pueden tener
/// frecuencia de cuadros variable.
nonisolated struct MuestreoDeFotogramas {
    private let intervalo: TimeInterval
    private var proximo: TimeInterval = 0

    /// Margen para que un cuadro que cae justo en el límite (por redondeo) no se pierda.
    private static let tolerancia: TimeInterval = 1e-4

    init(fpsMaximo: Double) {
        self.intervalo = fpsMaximo > 0 ? 1 / fpsMaximo : 0
    }

    /// `true` si el cuadro con ese timestamp (en segundos desde el inicio) debe analizarse.
    mutating func debeProcesar(timestamp: TimeInterval) -> Bool {
        guard timestamp + Self.tolerancia >= proximo else { return false }
        proximo = timestamp + intervalo
        return true
    }
}
