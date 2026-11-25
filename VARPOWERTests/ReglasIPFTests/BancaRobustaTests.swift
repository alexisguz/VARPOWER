import CoreGraphics
import Foundation
import Testing
@testable import VARPOWER

/// Reglas de banca (glúteos y pausa) con curvas a 30 cuadros por segundo, con temblor, huecos y cuadros erróneos.
/// Geometría: hombros y cadera separados 0.3 en horizontal (la escala corporal), la barra a `altura * 0.3` (altura en escalas corporales).
@MainActor
@Suite("Reglas de banca, robustas")
struct BancaRobustaTests {

    private struct Tramo {
        let segundos: TimeInterval
        let desde: Double
        let hasta: Double
    }

    private static let fps = 30.0

    private static func ruido(_ indice: Int) -> Double {
        let x = sin(Double(indice) * 12.9898) * 43758.5453
        return (x - x.rounded(.down)) * 2 - 1
    }

    private static func recorrer(_ tramos: [Tramo], _ cuerpo: (Int, TimeInterval, Double) -> Void) {
        var inicio = 0.0
        var indice = 0
        for tramo in tramos {
            let cuadros = Int((tramo.segundos * fps).rounded())
            for k in 0..<cuadros {
                let fraccion = Double(k) / Double(cuadros)
                let valor = tramo.desde + (tramo.hasta - tramo.desde) * 0.5 * (1 - cos(.pi * fraccion))
                cuerpo(indice, inicio + Double(k) / fps, valor)
                indice += 1
            }
            inicio += tramo.segundos
        }
    }

    /// Un press de banca: la `barra` sigue las fases dadas (en escalas corporales) y la cadera, las suyas.
    /// - `huecosDeMuñecas`: intervalos (en segundos) en los que las muñecas no se detectan (las tapa un disco).
    /// - `cuadrosErroneosDeCadera`: instantes en los que la cadera salta de lugar por un error de Vision.
    private func banca(
        barra: [Tramo],
        cadera: [Tramo]? = nil,
        ruido amplitud: Double = 0,
        deslizamientoHorizontal: Double = 0,
        huecosDeMuñecas: [ClosedRange<TimeInterval>] = [],
        cuadrosErroneosDeCadera: [TimeInterval] = []
    ) -> [Fotograma] {
        var alturasDeCadera: [Double] = []
        Self.recorrer(cadera ?? barra.map { Tramo(segundos: $0.segundos, desde: 0.667, hasta: 0.667) }) { _, _, valor in alturasDeCadera.append(valor) }

        var fotogramas: [Fotograma] = []
        Self.recorrer(barra) { indice, tiempo, alturaBarra in
            var altura = alturasDeCadera[min(indice, alturasDeCadera.count - 1)] + Self.ruido(indice + 7) * amplitud
            if cuadrosErroneosDeCadera.contains(where: { abs($0 - tiempo) < 0.5 / Self.fps }) { altura += 1.0 }
            let xCadera = 0.3 + deslizamientoHorizontal * tiempo
            var puntos: [NombreArticulacion: CGPoint] = [
                .caderaIzquierda: CGPoint(x: xCadera, y: altura * 0.3), .caderaDerecha: CGPoint(x: xCadera, y: altura * 0.3),
                // Atleta acostado: los hombros quedan a la misma altura que la cadera, 0.3 más allá en horizontal (la escala corporal).
                .hombroIzquierdo: CGPoint(x: xCadera + 0.3, y: altura * 0.3), .hombroDerecho: CGPoint(x: xCadera + 0.3, y: altura * 0.3)
            ]
            if !huecosDeMuñecas.contains(where: { $0.contains(tiempo) }) {
                let y = (alturaBarra + Self.ruido(indice) * amplitud) * 0.3
                puntos[.muñecaIzquierda] = CGPoint(x: 0.5, y: y)
                puntos[.muñecaDerecha] = CGPoint(x: 0.5, y: y)
            }
            fotogramas.append(Fotograma(timestamp: tiempo, puntos: puntos, confianzas: puntos.mapValues { _ in 0.9 }))
        }
        return fotogramas
    }

    /// Barra: lockout en 3.0 (1 s), baja 1.2 s al pecho (2.0), pausa `pausa` s, sube 1.0 s y sostiene 1 s.
    private func repeticion(pausa: TimeInterval) -> [Tramo] {
        [Tramo(segundos: 1.0, desde: 3.0, hasta: 3.0), Tramo(segundos: 1.2, desde: 3.0, hasta: 2.0),
         Tramo(segundos: pausa, desde: 2.0, hasta: 2.0), Tramo(segundos: 1.0, desde: 2.0, hasta: 3.0),
         Tramo(segundos: 1.0, desde: 3.0, hasta: 3.0)]
    }

    // MARK: - Pausa en el pecho

    @Test("Una pausa de 1 segundo es válida y se mide")
    func pausaDeUnSegundo() throws {
        let secuencia = banca(barra: repeticion(pausa: 1.0))

        #expect(verificarPausaEnPecho(secuencia) == nil)
        let medicion = try #require(medirPausaEnPecho(secuencia))
        // Una pausa de 1 s se mide como ~1.3 s: la barra frena al llegar al pecho y eso suma a la banda de contacto.
        #expect(medicion.duracion > 0.9 && medicion.duracion < 1.5, "duración = \(medicion.duracion)")
        #expect(abs(medicion.recorrido - 1.0) < 0.05)
    }

    @Test("Tocar y subir (sin pausa) es una violación, y la medición dice cuánto duró el contacto")
    func tocarYSubir() throws {
        let secuencia = banca(barra: repeticion(pausa: 0.0))

        guard case .sinPausaEnPecho(let tiempo) = verificarPausaEnPecho(secuencia) else {
            Issue.record("Se esperaba .sinPausaEnPecho")
            return
        }
        #expect(tiempo < 0.5, "tiempo = \(tiempo)")   // la barra pasa por la banda de contacto sin detenerse (frena un poco al llegar)
    }

    @Test("Una pausa corta de 0.4 s es una violación")
    func pausaCorta() throws {
        guard case .sinPausaEnPecho(let tiempo) = verificarPausaEnPecho(banca(barra: repeticion(pausa: 0.4))) else {
            Issue.record("Se esperaba .sinPausaEnPecho")
            return
        }
        #expect(tiempo > 0.4 && tiempo < 0.75, "tiempo = \(tiempo)")   // 0.4 s de pausa + lo que frena la barra: sigue bajo el mínimo
    }

    @Test("El temblor de Vision en el pecho no rompe una pausa válida")
    func pausaConTemblor() {
        // El ruido (±0.03 escalas) es menor al 5% del recorrido (0.05 escalas): la barra sigue "en contacto".
        #expect(verificarPausaEnPecho(banca(barra: repeticion(pausa: 1.2), ruido: 0.03)) == nil)
    }

    @Test("Un hueco corto (hasta 0.3 s) dentro de la pausa no la corta")
    func huecoCortoEnLaPausa() throws {
        // La pausa ocurre entre 2.2 s y 3.4 s; las muñecas se pierden 0.2 s en el medio.
        let secuencia = banca(barra: repeticion(pausa: 1.2), huecosDeMuñecas: [2.7...2.9])

        let medicion = try #require(medirPausaEnPecho(secuencia))

        #expect(medicion.duracion > 0.9, "duración = \(medicion.duracion)")
    }

    @Test("Un hueco largo corta la medición: no se inventan datos donde no se vio la barra")
    func huecoLargoEnLaPausa() throws {
        let secuencia = banca(barra: repeticion(pausa: 1.2), huecosDeMuñecas: [2.5...3.2])

        let medicion = try #require(medirPausaEnPecho(secuencia))

        #expect(medicion.duracion < 0.75, "duración = \(medicion.duracion)")
    }

    @Test("Si la barra casi no baja, no hay pausa (nunca tocó el pecho)")
    func barraQueNoBaja() throws {
        let sinBajar = banca(barra: [Tramo(segundos: 3, desde: 3.0, hasta: 3.0)])

        let medicion = try #require(medirPausaEnPecho(sinBajar))

        #expect(medicion.duracion == 0)
        #expect(verificarPausaEnPecho(sinBajar) == .sinPausaEnPecho(tiempoReal: 0))
    }

    @Test("La pausa no depende del tamaño del atleta en el cuadro")
    func pausaIndependienteDelTamaño() {
        // La medición se normaliza por la escala corporal: una pausa válida lo es a cualquier distancia.
        let lejos = banca(barra: repeticion(pausa: 1.0)).map { fotograma in
            Fotograma(
                timestamp: fotograma.timestamp,
                puntos: fotograma.puntos.mapValues { CGPoint(x: $0.x * 0.4, y: $0.y * 0.4) },
                confianzas: fotograma.confianzas
            )
        }

        #expect(verificarPausaEnPecho(lejos) == nil)
    }

    // MARK: - Glúteos en el banco

    private let apoyadoDeCadera = [Tramo(segundos: 5.2, desde: 0.667, hasta: 0.667)]

    @Test("Los glúteos apoyados, con temblor, son válidos")
    func gluteosApoyados() {
        #expect(verificarGluteosEnBanco(banca(barra: repeticion(pausa: 1.0), ruido: 0.03)) == nil)
    }

    @Test("Levantar los glúteos del banco se detecta y se mide cuánto subieron")
    func gluteosDespegados() throws {
        // La cadera sube 0.25 escalas durante la subida (de 3 s a 4.4 s) y vuelve.
        let cadera = [Tramo(segundos: 3.0, desde: 0.667, hasta: 0.667), Tramo(segundos: 0.5, desde: 0.667, hasta: 0.917),
                      Tramo(segundos: 0.9, desde: 0.917, hasta: 0.917), Tramo(segundos: 0.5, desde: 0.917, hasta: 0.667),
                      Tramo(segundos: 0.3, desde: 0.667, hasta: 0.667)]
        let secuencia = banca(barra: repeticion(pausa: 1.0), cadera: cadera)

        guard case .gluteosDespegados(let altura) = verificarGluteosEnBanco(secuencia) else {
            Issue.record("Se esperaba .gluteosDespegados")
            return
        }
        #expect(abs(altura - 0.25) < 0.03, "altura = \(altura)")
    }

    @Test("Deslizarse a lo largo del banco no es despegar los glúteos")
    func deslizamientoHorizontal() {
        #expect(verificarGluteosEnBanco(banca(barra: repeticion(pausa: 1.0), deslizamientoHorizontal: 0.05)) == nil)
    }

    @Test("Un cuadro suelto donde Vision ubicó mal la cadera no es despegar los glúteos")
    func cuadroErroneoDeCadera() {
        #expect(verificarGluteosEnBanco(banca(barra: repeticion(pausa: 1.0), cuadrosErroneosDeCadera: [3.3])) == nil)
    }

    @Test("Una subida chica de la cadera (5%) es tolerable; una de 15% no")
    func umbral() {
        func conSubida(_ delta: Double) -> [Fotograma] {
            let cadera = [Tramo(segundos: 2.0, desde: 0.667, hasta: 0.667), Tramo(segundos: 0.5, desde: 0.667, hasta: 0.667 + delta),
                          Tramo(segundos: 2.0, desde: 0.667 + delta, hasta: 0.667 + delta), Tramo(segundos: 0.7, desde: 0.667 + delta, hasta: 0.667)]
            return banca(barra: repeticion(pausa: 1.0), cadera: cadera)
        }

        #expect(verificarGluteosEnBanco(conSubida(0.05)) == nil)
        #expect(verificarGluteosEnBanco(conSubida(0.15)) != nil)
    }

    @Test("La posición inicial de la cadera es la mediana de los primeros cuadros, no un solo cuadro corrido")
    func baseRobusta() {
        // El primer cuadro tiene la cadera 1.0 más arriba por un error de Vision; el resto está apoyado.
        let secuencia = banca(barra: repeticion(pausa: 1.0), cuadrosErroneosDeCadera: [0.0])

        #expect(verificarGluteosEnBanco(secuencia) == nil)
    }

    // MARK: - Datos insuficientes

    @Test("Sin datos suficientes no se puede juzgar")
    func datosInsuficientes() {
        let sinHombros = banca(barra: repeticion(pausa: 1.0)).map { fotograma in
            Fotograma(
                timestamp: fotograma.timestamp,
                puntos: fotograma.puntos.filter { $0.key != .hombroIzquierdo && $0.key != .hombroDerecho },
                confianzas: fotograma.confianzas
            )
        }
        let sinMuñecas = banca(barra: repeticion(pausa: 1.0), huecosDeMuñecas: [0...10])

        #expect(verificarGluteosEnBanco(sinHombros) == .datosInsuficientes)
        #expect(verificarPausaEnPecho(sinHombros) == .datosInsuficientes)
        #expect(verificarPausaEnPecho(sinMuñecas) == .datosInsuficientes)
        #expect(verificarGluteosEnBanco([]) == .datosInsuficientes)
    }
}
