import XCTest
@testable import VARPOWER

/// Tests de ejemplo para ReglasSentadilla.swift. Sirven también como plantilla:
/// escribí los equivalentes para ReglasBanca.swift y ReglasPesoMuerto.swift
/// siguiendo el mismo patrón (armar Fotogramas a mano, sin cámara ni Vision).
final class ReglasSentadillaTests: XCTestCase {

    // MARK: - Fábrica de datos de prueba

    private func fotograma(t: TimeInterval, caderaY: Double, rodillaY: Double) -> Fotograma {
        Fotograma(
            timestamp: t,
            puntos: [
                .caderaIzquierda: CGPoint(x: 0.48, y: caderaY),
                .caderaDerecha: CGPoint(x: 0.52, y: caderaY),
                .rodillaIzquierda: CGPoint(x: 0.48, y: rodillaY),
                .rodillaDerecha: CGPoint(x: 0.52, y: rodillaY),
                .hombroIzquierdo: CGPoint(x: 0.48, y: caderaY + 0.30),
                .hombroDerecho: CGPoint(x: 0.52, y: caderaY + 0.30)
            ],
            confianzas: [
                .caderaIzquierda: 0.9, .caderaDerecha: 0.9,
                .rodillaIzquierda: 0.9, .rodillaDerecha: 0.9,
                .hombroIzquierdo: 0.9, .hombroDerecho: 0.9
            ]
        )
    }

    // MARK: - Tests

    func testSentadillaValidaConProfundidadYSinRebote() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.60, rodillaY: 0.30),
            fotograma(t: 0.2, caderaY: 0.45, rodillaY: 0.30),
            fotograma(t: 0.4, caderaY: 0.20, rodillaY: 0.30), // por debajo de la rodilla
            fotograma(t: 0.6, caderaY: 0.35, rodillaY: 0.30),
            fotograma(t: 0.8, caderaY: 0.60, rodillaY: 0.30)
        ]

        let resultado = validarSentadilla(secuencia)

        XCTAssertTrue(resultado.esValido)
        XCTAssertTrue(resultado.violaciones.isEmpty)
    }

    func testSentadillaInvalidaPorProfundidadInsuficiente() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.60, rodillaY: 0.30),
            fotograma(t: 0.2, caderaY: 0.45, rodillaY: 0.30),
            fotograma(t: 0.4, caderaY: 0.40, rodillaY: 0.30), // nunca baja de la rodilla
            fotograma(t: 0.6, caderaY: 0.60, rodillaY: 0.30)
        ]

        let resultado = validarSentadilla(secuencia)

        XCTAssertFalse(resultado.esValido)
        guard case .profundidadInsuficiente = resultado.violaciones.first else {
            return XCTFail("Se esperaba .profundidadInsuficiente, se obtuvo \(resultado.violaciones)")
        }
    }

    func testSentadillaConReboteEnElFondo() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.60, rodillaY: 0.30),
            fotograma(t: 0.2, caderaY: 0.20, rodillaY: 0.30), // mínimo (profundidad ok)
            fotograma(t: 0.4, caderaY: 0.28, rodillaY: 0.30), // empieza a subir
            fotograma(t: 0.6, caderaY: 0.24, rodillaY: 0.30), // vuelve a bajar: rebote
            fotograma(t: 0.8, caderaY: 0.60, rodillaY: 0.30)
        ]

        let resultado = validarSentadilla(secuencia)

        XCTAssertFalse(resultado.esValido)
        let tieneRebote = resultado.violaciones.contains {
            if case .reboteEnFondo = $0 { return true }
            return false
        }
        XCTAssertTrue(tieneRebote, "Se esperaba .reboteEnFondo entre las violaciones: \(resultado.violaciones)")
    }

    func testDatosInsuficientesConSecuenciaVacia() {
        let resultado = validarSentadilla([])

        XCTAssertFalse(resultado.esValido)
        guard case .datosInsuficientes = resultado.violaciones.first else {
            return XCTFail("Se esperaba .datosInsuficientes")
        }
    }
}
