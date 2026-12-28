import XCTest
@testable import VARPOWER

final class ReglasPesoMuertoTests: XCTestCase {

    private func fotograma(
        t: TimeInterval,
        caderaY: Double,
        rodillaDesvioX: Double = 0,
        barraY: Double
    ) -> Fotograma {
        let puntos: [NombreArticulacion: CGPoint] = [
            .hombroIzquierdo: CGPoint(x: 0.48, y: caderaY + 0.30),
            .hombroDerecho: CGPoint(x: 0.52, y: caderaY + 0.30),
            .caderaIzquierda: CGPoint(x: 0.48, y: caderaY),
            .caderaDerecha: CGPoint(x: 0.52, y: caderaY),
            .rodillaIzquierda: CGPoint(x: 0.48 + rodillaDesvioX, y: 0.30),
            .rodillaDerecha: CGPoint(x: 0.52 + rodillaDesvioX, y: 0.30),
            .tobilloIzquierdo: CGPoint(x: 0.48, y: 0.05),
            .tobilloDerecho: CGPoint(x: 0.52, y: 0.05),
            .muñecaIzquierda: CGPoint(x: 0.48, y: barraY),
            .muñecaDerecha: CGPoint(x: 0.52, y: barraY)
        ]
        return Fotograma(timestamp: t, puntos: puntos, confianzas: puntos.mapValues { _ in 0.9 })
    }

    private func levantamientoValido() -> [Fotograma] {
        [
            fotograma(t: 0.0, caderaY: 0.40, rodillaDesvioX: 0.10, barraY: 0.20),
            fotograma(t: 1.0, caderaY: 0.60, barraY: 0.40),
            fotograma(t: 1.5, caderaY: 0.60, barraY: 0.35),
            fotograma(t: 2.0, caderaY: 0.60, barraY: 0.28),
            fotograma(t: 2.5, caderaY: 0.60, barraY: 0.20)
        ]
    }

    func testBloqueoCompletoEsValido() {
        XCTAssertNil(verificarBloqueoRodilla(levantamientoValido()))
    }

    func testBloqueoIncompletoEsInvalidoYReportaAngulo() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.40, rodillaDesvioX: 0.10, barraY: 0.20),
            fotograma(t: 1.0, caderaY: 0.60, rodillaDesvioX: 0.06, barraY: 0.40),
            fotograma(t: 2.0, caderaY: 0.45, rodillaDesvioX: 0.00, barraY: 0.20)
        ]

        guard case .bloqueoIncompleto(let angulo) = verificarBloqueoRodilla(secuencia) else {
            return XCTFail("Se esperaba .bloqueoIncompleto")
        }
        XCTAssertLessThan(angulo, 170)
        XCTAssertGreaterThan(angulo, 140)
    }

    func testLockoutSeMideEnElPicoDeCaderaYNoEnElUltimoFotograma() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.40, rodillaDesvioX: 0.10, barraY: 0.20),
            fotograma(t: 1.0, caderaY: 0.60, rodillaDesvioX: 0.00, barraY: 0.40),
            fotograma(t: 2.0, caderaY: 0.35, rodillaDesvioX: 0.10, barraY: 0.15)
        ]

        XCTAssertNil(verificarBloqueoRodilla(secuencia))
    }

    func testBajadaRapidaConLaBarraAgarradaEsValida() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.40, barraY: 0.20),
            fotograma(t: 1.0, caderaY: 0.60, barraY: 0.40),
            fotograma(t: 2.0, caderaY: 0.60, barraY: 0.40),
            fotograma(t: 2.1, caderaY: 0.45, barraY: 0.20),
            fotograma(t: 2.2, caderaY: 0.45, barraY: 0.20)
        ]

        let resultado = validar(.pesoMuerto, secuencia: secuencia)

        XCTAssertTrue(resultado.esValido, "Violaciones inesperadas: \(resultado.violaciones)")
        XCTAssertTrue(resultado.advertencias.isEmpty)
    }

    func testBarraQueNoVuelveALaPlataformaQuedaParaRevisarSinAnular() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.40, barraY: 0.20),
            fotograma(t: 1.0, caderaY: 0.60, barraY: 0.55),
            fotograma(t: 2.0, caderaY: 0.60, barraY: 0.55),
            fotograma(t: 2.5, caderaY: 0.55, barraY: 0.38),
            fotograma(t: 3.0, caderaY: 0.55, barraY: 0.38)
        ]

        let resultado = validar(.pesoMuerto, secuencia: secuencia)

        XCTAssertTrue(resultado.esValido)
        guard case .barraNoVolvioALaPlataforma(let diferencia) = resultado.advertencias.first else {
            return XCTFail("Se esperaba una advertencia, hubo \(resultado.advertencias)")
        }
        XCTAssertEqual(diferencia, 0.6, accuracy: 0.01)
    }

    func testUnaDiferenciaChicaAlApoyarNoSeMarca() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.40, barraY: 0.20),
            fotograma(t: 1.0, caderaY: 0.60, barraY: 0.50),
            fotograma(t: 2.0, caderaY: 0.50, barraY: 0.26),
            fotograma(t: 2.5, caderaY: 0.50, barraY: 0.26)
        ]

        XCTAssertNil(verificarRegresoALaPlataforma(secuencia))
    }

    func testPesoMuertoValidoCompleto() {
        let resultado = validar(.pesoMuerto, secuencia: levantamientoValido())

        XCTAssertTrue(resultado.esValido, "Violaciones inesperadas: \(resultado.violaciones)")
    }

    func testSecuenciaVaciaDaDatosInsuficientes() {
        let resultado = validarPesoMuerto([])

        XCTAssertFalse(resultado.esValido)
        XCTAssertEqual(resultado.veredicto, .incompleto)
        XCTAssertEqual(resultado.reglasNoEvaluables, [.bloqueoDeRodillas, .controlDeLaBarra])
    }
}
