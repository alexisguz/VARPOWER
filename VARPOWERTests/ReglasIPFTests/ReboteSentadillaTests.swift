import CoreGraphics
import Foundation
import Testing
@testable import VARPOWER

/// Regla del rebote en el fondo de la sentadilla (medida sobre la cadera).
/// Las curvas están en escalas corporales (distancia hombro-cadera): de pie = 2.0, fondo = 1.0.
@Suite("Rebote en el fondo de la sentadilla")
struct ReboteSentadillaTests {

    private struct Tramo {
        let segundos: TimeInterval
        let desde: Double
        let hasta: Double
    }

    private static let fps = 30.0

    /// Ruido determinista en [-1, 1].
    private static func ruido(_ indice: Int) -> Double {
        let x = sin(Double(indice) * 12.9898) * 43758.5453
        return (x - x.rounded(.down)) * 2 - 1
    }

    /// Fotogramas a 30 fps. Cadera a `altura * 0.3 * tamaño`, hombros 0.3 * tamaño más arriba, rodillas fijas.
    private func sentadilla(
        _ tramos: [Tramo],
        ruido amplitud: Double = 0,
        tamaño: Double = 1,
        cuadroErroneo: (instante: TimeInterval, altura: Double)? = nil
    ) -> [Fotograma] {
        var fotogramas: [Fotograma] = []
        var inicio = 0.0
        var indice = 0
        for tramo in tramos {
            let cuadros = Int((tramo.segundos * Self.fps).rounded())
            for k in 0..<cuadros {
                let fraccion = Double(k) / Double(cuadros)
                let timestamp = inicio + Double(k) / Self.fps
                var altura = tramo.desde + (tramo.hasta - tramo.desde) * 0.5 * (1 - cos(.pi * fraccion))
                altura += Self.ruido(indice) * amplitud
                if let cuadroErroneo, abs(timestamp - cuadroErroneo.instante) < 0.5 / Self.fps { altura = cuadroErroneo.altura }
                let cadera = altura * 0.3 * tamaño
                let puntos: [NombreArticulacion: CGPoint] = [
                    .caderaIzquierda: CGPoint(x: 0.48, y: cadera), .caderaDerecha: CGPoint(x: 0.52, y: cadera),
                    .hombroIzquierdo: CGPoint(x: 0.48, y: cadera + 0.3 * tamaño), .hombroDerecho: CGPoint(x: 0.52, y: cadera + 0.3 * tamaño),
                    .rodillaIzquierda: CGPoint(x: 0.48, y: 0.45 * tamaño), .rodillaDerecha: CGPoint(x: 0.52, y: 0.45 * tamaño)
                ]
                fotogramas.append(Fotograma(timestamp: timestamp, puntos: puntos, confianzas: puntos.mapValues { _ in 0.9 }))
                indice += 1
            }
            inicio += tramo.segundos
        }
        return fotogramas
    }

    /// De pie 1 s, baja 1.5 s, pausa 0.3 s en el fondo, sube 1.2 s hasta 2.0 y queda de pie 1 s.
    private let sentadillaLimpia = [
        Tramo(segundos: 1.0, desde: 2, hasta: 2), Tramo(segundos: 1.5, desde: 2, hasta: 1),
        Tramo(segundos: 0.3, desde: 1, hasta: 1), Tramo(segundos: 1.2, desde: 1, hasta: 2),
        Tramo(segundos: 1.0, desde: 2, hasta: 2)
    ]

    // MARK: - Lo que NO es rebote

    @Test("Una sentadilla limpia no tiene rebote")
    func limpia() {
        #expect(verificarRebote(sentadilla(sentadillaLimpia)) == nil)
        #expect(medirReboteDeLaCadera(sentadilla(sentadillaLimpia))?.peorCaida == 0)
    }

    @Test("El temblor de Vision no es rebote")
    func temblor() {
        for amplitud in [0.01, 0.02, 0.03] {
            #expect(verificarRebote(sentadilla(sentadillaLimpia, ruido: amplitud)) == nil, "amplitud \(amplitud)")
        }
    }

    @Test("El temblor sobre un tramo plano (pausa larga en el fondo) no es rebote")
    func temblorEnUnaPausaLarga() throws {
        // Es el caso que exige la tolerancia: sin pendiente que tape el ruido, el temblor genera
        // subidas y bajadas pequeñas. En el video real el ruido en reposo fue de ±1-2% de la escala.
        let pausaLarga = [
            Tramo(segundos: 1.0, desde: 2, hasta: 2), Tramo(segundos: 1.5, desde: 2, hasta: 1),
            Tramo(segundos: 2.0, desde: 1, hasta: 1), Tramo(segundos: 1.2, desde: 1, hasta: 2),
            Tramo(segundos: 1.0, desde: 2, hasta: 2)
        ]

        // Ruido de ±2% (el nivel real): queda con buen margen bajo el límite de 5%.
        let normal = try #require(medirReboteDeLaCadera(sentadilla(pausaLarga, ruido: 0.02)))
        #expect(normal.peorCaida < 0.04, "peor caída \(normal.peorCaida)")
        #expect(verificarRebote(sentadilla(pausaLarga, ruido: 0.02)) == nil)

        // Ruido de ±3%: es el LÍMITE. La peor caída medida ronda el 4.9%, justo bajo la tolerancia de 5%.
        // Si este caso empieza a fallar al ajustar la regla, hay que revisar la tolerancia con video real.
        #expect(verificarRebote(sentadilla(pausaLarga, ruido: 0.03)) == nil)
    }

    @Test("Un cuadro suelto donde Vision ubicó mal la cadera no es rebote")
    func cuadroErroneo() {
        // En plena subida (a 3.0 s), un cuadro donde la cadera "salta" muy abajo.
        let secuencia = sentadilla(sentadillaLimpia, cuadroErroneo: (instante: 3.0, altura: 0.2))

        #expect(verificarRebote(secuencia) == nil)
    }

    @Test("Una pausa larga en el fondo no es rebote")
    func pausaEnElFondo() {
        let conPausa = [
            Tramo(segundos: 1.0, desde: 2, hasta: 2), Tramo(segundos: 1.5, desde: 2, hasta: 1),
            Tramo(segundos: 1.5, desde: 1, hasta: 1), Tramo(segundos: 1.2, desde: 1, hasta: 2)
        ]

        #expect(verificarRebote(sentadilla(conPausa)) == nil)
    }

    @Test("Trabarse a mitad de la subida sin bajar no es rebote")
    func trabaEnLaSubida() {
        let conTraba = [
            Tramo(segundos: 1.0, desde: 2, hasta: 2), Tramo(segundos: 1.5, desde: 2, hasta: 1),
            Tramo(segundos: 0.8, desde: 1, hasta: 1.5), Tramo(segundos: 0.4, desde: 1.5, hasta: 1.5),   // pausa a mitad de camino
            Tramo(segundos: 0.8, desde: 1.5, hasta: 2)
        ]

        #expect(verificarRebote(sentadilla(conTraba)) == nil)
    }

    @Test("Lo que pasa después de ponerse de pie no es rebote (aunque el video no esté recortado)")
    func movimientoPosterior() {
        let conPosterior = sentadillaLimpia + [
            Tramo(segundos: 0.25, desde: 2, hasta: 1.6),   // se agacha rápido a soltar el peso
            Tramo(segundos: 0.5, desde: 1.6, hasta: 1.6),
            Tramo(segundos: 0.6, desde: 1.6, hasta: 2)
        ]

        #expect(verificarRebote(sentadilla(conPosterior)) == nil)
    }

    @Test("El balanceo de un solo cuadro estando de pie no es rebote")
    func balanceoDeUnCuadro() {
        // Es lo que pasaba en el video real: la cadera baja un 5% en un cuadro, ya de pie y quieto.
        let secuencia = sentadilla(sentadillaLimpia, cuadroErroneo: (instante: 4.3, altura: 1.9))

        #expect(verificarRebote(secuencia) == nil)
    }

    // MARK: - Lo que SÍ es rebote

    private let conRebote = [
        Tramo(segundos: 1.0, desde: 2, hasta: 2), Tramo(segundos: 1.5, desde: 2, hasta: 1),
        Tramo(segundos: 0.4, desde: 1, hasta: 1.3),   // empieza a subir...
        Tramo(segundos: 0.4, desde: 1.3, hasta: 1.1), // ...y vuelve a bajar: rebote
        Tramo(segundos: 1.2, desde: 1.1, hasta: 2), Tramo(segundos: 1.0, desde: 2, hasta: 2)
    ]

    @Test("Subir y volver a bajar es rebote, y se mide cuánto bajó")
    func reboteReal() throws {
        let secuencia = sentadilla(conRebote)

        #expect(verificarRebote(secuencia) == .reboteEnFondo)
        let medicion = try #require(medirReboteDeLaCadera(secuencia))
        #expect(abs(medicion.peorCaida - 0.2) < 0.03, "peorCaida = \(medicion.peorCaida)")   // bajó de 1.3 a 1.1
        #expect(medicion.tiempoDeLaCaida > 3.0 && medicion.tiempoDeLaCaida < 3.5)
    }

    @Test("Un rebote chico pero claro (8% de la escala) se detecta")
    func reboteChico() {
        let chico = [
            Tramo(segundos: 1.0, desde: 2, hasta: 2), Tramo(segundos: 1.5, desde: 2, hasta: 1),
            Tramo(segundos: 0.4, desde: 1, hasta: 1.2), Tramo(segundos: 0.4, desde: 1.2, hasta: 1.12),
            Tramo(segundos: 1.2, desde: 1.12, hasta: 2), Tramo(segundos: 1.0, desde: 2, hasta: 2)
        ]

        #expect(verificarRebote(sentadilla(chico)) == .reboteEnFondo)
    }

    @Test("Un rebote se detecta aunque haya temblor")
    func reboteConTemblor() {
        #expect(verificarRebote(sentadilla(conRebote, ruido: 0.02)) == .reboteEnFondo)
    }

    @Test("Un rebote se detecta aunque el video termine antes de volver a pararse")
    func reboteConVideoCortado() {
        let cortado = Array(conRebote.prefix(4))   // termina justo después de volver a bajar

        #expect(verificarRebote(sentadilla(cortado)) == .reboteEnFondo)
    }

    @Test("El resultado no depende del tamaño del atleta en el cuadro")
    func independienteDeLaEscala() {
        #expect(verificarRebote(sentadilla(conRebote, tamaño: 0.4)) == .reboteEnFondo)
        #expect(verificarRebote(sentadilla(sentadillaLimpia, ruido: 0.02, tamaño: 0.4)) == nil)
    }

    // MARK: - Medición

    @Test("La medición informa el fondo y el momento en que vuelve a estar de pie")
    func mediciones() throws {
        let medicion = try #require(medirReboteDeLaCadera(sentadilla(sentadillaLimpia)))

        #expect(abs(medicion.tiempoDelFondo - 2.5) < 0.4)   // el fondo va de 2.5 a 2.8 s
        let retorno = try #require(medicion.tiempoDelRetorno)
        #expect(retorno > 3.8 && retorno < 4.2)             // vuelve a pie hacia los 4.0 s
    }

    @Test("Si el video termina antes de volver a pararse, no hay momento de retorno")
    func sinRetorno() throws {
        let cortado = Array(sentadillaLimpia.prefix(3))   // termina en el fondo

        let medicion = try #require(medirReboteDeLaCadera(sentadilla(cortado + [Tramo(segundos: 0.5, desde: 1, hasta: 1.3)])))

        #expect(medicion.tiempoDelRetorno == nil)
    }

    // MARK: - Datos insuficientes

    @Test("Sin datos suficientes no se puede medir el rebote")
    func datosInsuficientes() {
        let sinHombros = sentadilla(sentadillaLimpia).map { fotograma in
            Fotograma(
                timestamp: fotograma.timestamp,
                puntos: fotograma.puntos.filter { $0.key != .hombroIzquierdo && $0.key != .hombroDerecho },
                confianzas: fotograma.confianzas
            )
        }

        #expect(verificarRebote([]) == .datosInsuficientes)
        #expect(verificarRebote(Array(sentadilla(sentadillaLimpia).prefix(2))) == .datosInsuficientes)
        #expect(verificarRebote(sinHombros) == .datosInsuficientes)
    }

    @Test("La sentadilla completa combina profundidad y rebote")
    func validarSentadillaCompleta() {
        #expect(validarSentadilla(sentadilla(sentadillaLimpia)).esValido)
        #expect(validarSentadilla(sentadilla(conRebote)).violaciones.contains(.reboteEnFondo))
    }
}
