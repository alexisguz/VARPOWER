import XCTest
@testable import VARPOWER

/// Tests de ReglasBanca.swift. Fotogramas armados a mano (sin cámara ni Vision).
///
/// Geometría de los datos de prueba (coordenadas Vision, Y crece hacia ARRIBA):
/// - Cadera en `caderaY`, hombros 0.30 más arriba → escala corporal = 0.30.
/// - Pecho ≈ punto medio de los hombros; barra ≈ punto medio de las muñecas.
/// - "Tocando el pecho" = barra a menos de 0.15 * escala = 0.045 del pecho.
/// - Glúteos despegados = cadera se mueve más de 0.10 * escala = 0.03 de su posición inicial.
final class ReglasBancaTests: XCTestCase {

    // MARK: - Fábrica de datos de prueba

    private func fotograma(t: TimeInterval, caderaY: Double = 0.20, barraY: Double) -> Fotograma {
        let hombroY = caderaY + 0.30
        let puntos: [NombreArticulacion: CGPoint] = [
            .caderaIzquierda: CGPoint(x: 0.48, y: caderaY),
            .caderaDerecha: CGPoint(x: 0.52, y: caderaY),
            .hombroIzquierdo: CGPoint(x: 0.48, y: hombroY),
            .hombroDerecho: CGPoint(x: 0.52, y: hombroY),
            .muñecaIzquierda: CGPoint(x: 0.48, y: barraY),
            .muñecaDerecha: CGPoint(x: 0.52, y: barraY)
        ]
        return Fotograma(timestamp: t, puntos: puntos, confianzas: puntos.mapValues { _ in 0.9 })
    }

    /// Barra a la altura del pecho (hombros en y = 0.50 con la cadera por defecto).
    private let barraEnPecho = 0.50

    // MARK: - Glúteos en el banco

    func testGluteosApoyadosEsValido() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.200, barraY: 0.90),
            fotograma(t: 0.5, caderaY: 0.205, barraY: 0.50), // temblor chico, dentro de tolerancia
            fotograma(t: 1.0, caderaY: 0.200, barraY: 0.90)
        ]

        XCTAssertNil(verificarGluteosEnBanco(secuencia))
    }

    func testGluteosDespegadosDelBanco() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.20, barraY: 0.90),
            fotograma(t: 0.5, caderaY: 0.28, barraY: 0.50), // cadera sube 0.08 > 0.03
            fotograma(t: 1.0, caderaY: 0.20, barraY: 0.90)
        ]

        guard case .gluteosDespegados(let diferencia) = verificarGluteosEnBanco(secuencia) else {
            return XCTFail("Se esperaba .gluteosDespegados")
        }
        // Cadera sube 0.08 con escala 0.30 → 0.08 / 0.30 ≈ 0.267
        XCTAssertEqual(diferencia, 0.08 / 0.30, accuracy: 0.001)
    }

    // MARK: - Pausa en el pecho

    func testPausaSuficienteEsValida() {
        let secuencia = [
            fotograma(t: 0.00, barraY: 0.90),
            fotograma(t: 0.75, barraY: 0.60),
            fotograma(t: 1.00, barraY: barraEnPecho), // llega al pecho
            fotograma(t: 1.25, barraY: barraEnPecho), // quieta 0.25 s
            fotograma(t: 1.50, barraY: barraEnPecho), // 0.50 s
            fotograma(t: 1.75, barraY: barraEnPecho), // 0.75 s → cumple el mínimo
            fotograma(t: 2.00, barraY: 0.90)
        ]

        XCTAssertNil(verificarPausaEnPecho(secuencia))
    }

    func testPausaDemasiadoCortaEsInvalida() {
        let secuencia = [
            fotograma(t: 0.00, barraY: 0.90),
            fotograma(t: 1.00, barraY: barraEnPecho),
            fotograma(t: 1.25, barraY: barraEnPecho), // solo 0.25 s quieta
            fotograma(t: 1.50, barraY: 0.90)
        ]

        guard case .sinPausaEnPecho(let tiempo) = verificarPausaEnPecho(secuencia) else {
            return XCTFail("Se esperaba .sinPausaEnPecho")
        }
        XCTAssertEqual(tiempo, 0.25, accuracy: 0.001) // llegó a estar quieta 0.25 s
    }

    func testRebotePasandoPorElPechoSinQuietudEsInvalido() {
        // La barra toca el pecho pero sigue en movimiento rápido: no cuenta como pausa.
        let secuencia = [
            fotograma(t: 0.0, barraY: 0.90),
            fotograma(t: 0.2, barraY: 0.60),
            fotograma(t: 0.4, barraY: barraEnPecho),
            fotograma(t: 0.6, barraY: 0.60),
            fotograma(t: 0.8, barraY: 0.90)
        ]

        guard case .sinPausaEnPecho(let tiempo) = verificarPausaEnPecho(secuencia) else {
            return XCTFail("Se esperaba .sinPausaEnPecho")
        }
        XCTAssertEqual(tiempo, 0, accuracy: 0.001) // nunca estuvo quieta
    }

    func testQuietudLejosDelPechoNoCuentaComoPausa() {
        // Barra quieta, pero arriba (en lockout), no tocando el pecho.
        let secuencia = (0..<8).map { fotograma(t: Double($0) * 0.25, barraY: 0.90) }

        guard case .sinPausaEnPecho(let tiempo) = verificarPausaEnPecho(secuencia) else {
            return XCTFail("Se esperaba .sinPausaEnPecho")
        }
        XCTAssertEqual(tiempo, 0, accuracy: 0.001) // quieta, pero nunca tocó el pecho
    }

    // MARK: - Integración y datos insuficientes

    func testPressBancaValidoCompleto() {
        let secuencia = [
            fotograma(t: 0.00, barraY: 0.90),
            fotograma(t: 0.75, barraY: 0.60),
            fotograma(t: 1.00, barraY: barraEnPecho),
            fotograma(t: 1.25, barraY: barraEnPecho),
            fotograma(t: 1.50, barraY: barraEnPecho),
            fotograma(t: 1.75, barraY: barraEnPecho),
            fotograma(t: 2.00, barraY: 0.90)
        ]

        let resultado = validar(.pressBanca, secuencia: secuencia)

        XCTAssertTrue(resultado.esValido, "Violaciones inesperadas: \(resultado.violaciones)")
    }

    func testPressBancaConAmbasViolaciones() {
        let secuencia = [
            fotograma(t: 0.0, caderaY: 0.20, barraY: 0.90),
            fotograma(t: 0.2, caderaY: 0.30, barraY: 0.60),
            fotograma(t: 0.4, caderaY: 0.30, barraY: 0.60),
            fotograma(t: 0.6, caderaY: 0.20, barraY: 0.90)
        ]

        let resultado = validar(.pressBanca, secuencia: secuencia)

        XCTAssertFalse(resultado.esValido)
        XCTAssertTrue(resultado.violaciones.contains { if case .gluteosDespegados = $0 { return true }; return false })
        XCTAssertTrue(resultado.violaciones.contains { if case .sinPausaEnPecho = $0 { return true }; return false })
    }

    func testSecuenciaVaciaDaDatosInsuficientes() {
        let resultado = validarPressBanca([])

        XCTAssertFalse(resultado.esValido)
        XCTAssertTrue(resultado.violaciones.contains(.datosInsuficientes))
    }
}
