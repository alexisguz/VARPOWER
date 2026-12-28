import Foundation

nonisolated struct MuestreoDeFotogramas {
    private let intervalo: TimeInterval
    private var proximo: TimeInterval = 0

    private static let tolerancia: TimeInterval = 1e-4

    init(fpsMaximo: Double) {
        self.intervalo = fpsMaximo > 0 ? 1 / fpsMaximo : 0
    }

    mutating func debeProcesar(timestamp: TimeInterval) -> Bool {
        guard timestamp + Self.tolerancia >= proximo else { return false }
        proximo = timestamp + intervalo
        return true
    }
}
