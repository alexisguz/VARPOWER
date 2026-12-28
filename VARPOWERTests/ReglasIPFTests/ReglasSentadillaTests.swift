import XCTest
@testable import VARPOWER

final class ReglasSentadillaTests: XCTestCase {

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

    func testSentadillaValidaConProfundidadYSinRebote() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.60, rodillaY: 0.30),
            fotograma(t: 0.2, caderaY: 0.45, rodillaY: 0.30),
            fotograma(t: 0.4, caderaY: 0.20, rodillaY: 0.30),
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
            fotograma(t: 0.4, caderaY: 0.40, rodillaY: 0.30),
            fotograma(t: 0.6, caderaY: 0.60, rodillaY: 0.30)
        ]

        let resultado = validarSentadilla(secuencia)

        XCTAssertFalse(resultado.esValido)
        guard case .profundidadInsuficiente(let deficit) = resultado.violaciones.first else {
            return XCTFail("Se esperaba .profundidadInsuficiente, se obtuvo \(resultado.violaciones)")
        }
        XCTAssertEqual(deficit, 0.10 / 0.30, accuracy: 0.001)
    }

    func testDeficitEsElDelLadoMasCercanoACumplir() {
        let secuencia = [
            Fotograma(
                timestamp: 0,
                puntos: [
                    .caderaIzquierda: CGPoint(x: 0.48, y: 0.40), .caderaDerecha: CGPoint(x: 0.52, y: 0.35),
                    .rodillaIzquierda: CGPoint(x: 0.48, y: 0.30), .rodillaDerecha: CGPoint(x: 0.52, y: 0.30),
                    .hombroIzquierdo: CGPoint(x: 0.48, y: 0.70), .hombroDerecho: CGPoint(x: 0.52, y: 0.70)
                ],
                confianzas: [
                    .caderaIzquierda: 0.9, .caderaDerecha: 0.9, .rodillaIzquierda: 0.9,
                    .rodillaDerecha: 0.9, .hombroIzquierdo: 0.9, .hombroDerecho: 0.9
                ]
            )
        ]

        guard case .profundidadInsuficiente(let deficit) = verificarProfundidad(secuencia) else {
            return XCTFail("Se esperaba .profundidadInsuficiente")
        }
        XCTAssertEqual(deficit, 0.05 / 0.325, accuracy: 0.001)
    }

    func testSentadillaConReboteEnElFondo() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.60, rodillaY: 0.30),
            fotograma(t: 0.2, caderaY: 0.20, rodillaY: 0.30),
            fotograma(t: 0.4, caderaY: 0.28, rodillaY: 0.30),
            fotograma(t: 0.6, caderaY: 0.24, rodillaY: 0.30),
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
        XCTAssertEqual(resultado.veredicto, .incompleto)
        XCTAssertEqual(resultado.reglasNoEvaluables, [.profundidad, .rebote])
        XCTAssertTrue(resultado.violaciones.isEmpty)
    }
}
