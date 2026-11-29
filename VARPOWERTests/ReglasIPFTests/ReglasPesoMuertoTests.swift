import XCTest
@testable import VARPOWER

/// Tests de ReglasPesoMuerto.swift. Fotogramas armados a mano (sin cámara ni Vision).
///
/// Geometría de los datos de prueba (coordenadas Vision, Y crece hacia ARRIBA):
/// - Hombros 0.30 sobre la cadera → escala corporal = 0.30.
/// - Rodilla en y = 0.30 y tobillo en y = 0.05, ambos en x de la cadera, salvo
///   `rodillaDesvioX` que desplaza la rodilla y reduce el ángulo (0 → ~180°, 0.06 → ~153°).
/// - Lockout válido: ángulo de rodilla >= 170° en el frame de cadera más alta.
/// - Control de la barra: la velocidad no anula; ver `SueltaDeBarraTests` para la suelta.
final class ReglasPesoMuertoTests: XCTestCase {

    // MARK: - Fábrica de datos de prueba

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

    /// Peso muerto correcto: sube, bloquea en t = 1.0 y devuelve la barra despacio.
    private func levantamientoValido() -> [Fotograma] {
        [
            fotograma(t: 0.0, caderaY: 0.40, rodillaDesvioX: 0.10, barraY: 0.20),
            fotograma(t: 1.0, caderaY: 0.60, barraY: 0.40), // lockout: cadera en su punto más alto
            fotograma(t: 1.5, caderaY: 0.60, barraY: 0.35),
            fotograma(t: 2.0, caderaY: 0.60, barraY: 0.28),
            fotograma(t: 2.5, caderaY: 0.60, barraY: 0.20)
        ]
    }

    // MARK: - Bloqueo de rodilla

    func testBloqueoCompletoEsValido() {
        XCTAssertNil(verificarBloqueoRodilla(levantamientoValido()))
    }

    func testBloqueoIncompletoEsInvalidoYReportaAngulo() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.40, rodillaDesvioX: 0.10, barraY: 0.20),
            fotograma(t: 1.0, caderaY: 0.60, rodillaDesvioX: 0.06, barraY: 0.40), // rodilla sin extender (~153°)
            fotograma(t: 2.0, caderaY: 0.45, rodillaDesvioX: 0.00, barraY: 0.20)
        ]

        guard case .bloqueoIncompleto(let angulo) = verificarBloqueoRodilla(secuencia) else {
            return XCTFail("Se esperaba .bloqueoIncompleto")
        }
        XCTAssertLessThan(angulo, 170)
        XCTAssertGreaterThan(angulo, 140)
    }

    func testLockoutSeMideEnElPicoDeCaderaYNoEnElUltimoFotograma() {
        // El último frame tiene la rodilla flexionada (el atleta ya devolvió la barra),
        // pero el lockout real fue en t = 1.0 y estaba completo: debe ser válido.
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.40, rodillaDesvioX: 0.10, barraY: 0.20),
            fotograma(t: 1.0, caderaY: 0.60, rodillaDesvioX: 0.00, barraY: 0.40),
            fotograma(t: 2.0, caderaY: 0.35, rodillaDesvioX: 0.10, barraY: 0.15)
        ]

        XCTAssertNil(verificarBloqueoRodilla(secuencia))
    }

    // MARK: - Control de la barra

    func testBajadaRapidaConLaBarraAgarradaEsValida() {
        // Antes esto era "pérdida de control". El reglamento anula soltar la barra, no bajarla rápido.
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
        // Las muñecas quedan 0.18 por encima del nivel inicial = 0.6 escalas (margen 0.35).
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
        // 0.06 / 0.30 = 0.2 escalas, dentro del margen.
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.40, barraY: 0.20),
            fotograma(t: 1.0, caderaY: 0.60, barraY: 0.50),
            fotograma(t: 2.0, caderaY: 0.50, barraY: 0.26),
            fotograma(t: 2.5, caderaY: 0.50, barraY: 0.26)
        ]

        XCTAssertNil(verificarRegresoALaPlataforma(secuencia))
    }

    // MARK: - Integración y datos insuficientes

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
