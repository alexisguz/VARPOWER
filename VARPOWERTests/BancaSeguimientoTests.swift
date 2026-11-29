import CoreGraphics
import Foundation
import Testing
@testable import VARPOWER

/// Arma el seguimiento de un press de banca a 30 cuadros por segundo.
/// La barra va de 1 (bloqueo) a 0 (pecho); las demás medidas se expresan como fracción de ese recorrido
/// (descensos) o del diámetro del disco (cadera).
private enum Sintetico {
    struct Tramo {
        let segundos: TimeInterval
        let desde: Double
        let hasta: Double
        init(_ segundos: TimeInterval, _ desde: Double, _ hasta: Double) {
            self.segundos = segundos
            self.desde = desde
            self.hasta = hasta
        }
    }

    static let fps = 30.0
    static let diametro = 0.16
    static let recorrido = 0.10
    static let recorridoLejano = 0.04

    static func curva(_ tramos: [Tramo]) -> [Double] {
        tramos.flatMap { tramo in
            let cuadros = Int((tramo.segundos * fps).rounded())
            return (0..<cuadros).map { k in
                tramo.desde + (tramo.hasta - tramo.desde) * 0.5 * (1 - cos(.pi * Double(k) / Double(cuadros)))
            }
        }
    }

    /// Bloqueo 1 s, baja en 1.2 s, quieta `pausa` s, sube en 1 s y se queda arriba 1.5 s.
    static func repeticion(pausa: TimeInterval) -> [Tramo] {
        [Tramo(1.0, 1, 1), Tramo(1.2, 1, 0), Tramo(pausa, 0, 0), Tramo(1.0, 0, 1), Tramo(1.5, 1, 1)]
    }

    /// Como `repeticion`, pero al subir llega a `hasta`, baja `caida` y termina de empujar.
    static func conDescenso(_ caida: Double, desde hasta: Double = 0.55) -> [Tramo] {
        [Tramo(1.0, 1, 1), Tramo(1.2, 1, 0), Tramo(1.5, 0, 0), Tramo(0.6, 0, hasta),
         Tramo(0.6, hasta, hasta - caida), Tramo(0.8, hasta - caida, 1), Tramo(1.0, 1, 1)]
    }

    static func posiciones(_ alturas: [Double], base: Double, escala: Double, x: Double, ancho: Double, alto: Double) -> [PosicionSeguida] {
        alturas.enumerated().map { i, altura in
            PosicionSeguida(tiempo: Double(i) / fps, centroX: x, centroY: base + altura * escala, ancho: ancho, alto: alto, confianza: 0.95)
        }
    }

    /// - Parameters:
    ///   - barra: Recorrido del disco cercano. El lejano la copia salvo que se indique `barraLejana`.
    ///   - subidaDeCadera: Subida de la cadera en cada instante, como fracción del diámetro del disco.
    static func banca(
        _ barra: [Tramo],
        barraLejana: [Tramo]? = nil,
        subidaDeCadera: (TimeInterval) -> Double = { _ in 0 }
    ) -> SeguimientoDeBanca {
        let cercano = curva(barra)
        let lejano = curva(barraLejana ?? barra)
        let cadera = cercano.indices.map { subidaDeCadera(Double($0) / fps) }
        return SeguimientoDeBanca(
            diametroDelDisco: diametro,
            discoCercano: posiciones(cercano, base: 0.46, escala: recorrido, x: 0.25, ancho: 0.28, alto: diametro),
            discoLejano: posiciones(lejano, base: 0.46, escala: recorridoLejano, x: 0.45, ancho: 0.12, alto: 0.09),
            cadera: posiciones(cadera, base: 0.43, escala: diametro, x: 0.57, ancho: 0.15, alto: 0.045)
        )
    }
}

private func estado(_ regla: ReglaIPF, _ evaluacion: EvaluacionDeBanca) -> EstadoDeRegla? {
    evaluacion.validacion.reglas.first { $0.regla == regla }?.estado
}

private func evaluar(_ seguimiento: SeguimientoDeBanca) throws -> EvaluacionDeBanca {
    try evaluarBanca(seguimiento).get()
}

// MARK: - Datos sintéticos

@MainActor
@Suite("Banca por seguimiento: pausa")
struct PausaDeBancaTests {

    @Test("Una pausa clara es válida y las tres reglas se cumplen")
    func pausaClara() throws {
        let evaluacion = try evaluar(Sintetico.banca(Sintetico.repeticion(pausa: 1.5)))

        #expect(evaluacion.validacion.veredicto == .valido)
        #expect(evaluacion.validacion.reglasCumplidas == [.pausaEnPecho, .descensoEnLaSubida, .gluteosEnBanco])
    }

    @Test("Tocar y subir es nulo")
    func tocarYSubir() throws {
        let evaluacion = try evaluar(Sintetico.banca(Sintetico.repeticion(pausa: 0)))

        #expect(evaluacion.validacion.veredicto == .nulo)
        guard case .noCumple(.sinPausaEnPecho(let tiempo)) = estado(.pausaEnPecho, evaluacion) else {
            Issue.record("Se esperaba .sinPausaEnPecho")
            return
        }
        #expect(tiempo < 0.5, "tiempo = \(tiempo)")
    }

    @Test("Una pausa de medio segundo no alcanza: el frenado casi no se cuenta")
    func pausaCorta() throws {
        let medicion = try #require(try evaluar(Sintetico.banca(Sintetico.repeticion(pausa: 0.5))).pausa)

        #expect(medicion.duracion >= 0.5 && medicion.duracion < 0.9, "duración = \(medicion.duracion)")
    }

    @Test("Un temblor del seguidor del 1% del recorrido no corta la pausa")
    func temblor() throws {
        var seguimiento = Sintetico.banca(Sintetico.repeticion(pausa: 1.3))
        let ruidoso = seguimiento.discoCercano.enumerated().map { i, p in
            PosicionSeguida(tiempo: p.tiempo, centroX: p.centroX, centroY: p.centroY + (i % 3 == 0 ? 0.001 : 0), ancho: p.ancho, alto: p.alto, confianza: p.confianza)
        }
        seguimiento = SeguimientoDeBanca(diametroDelDisco: seguimiento.diametroDelDisco, discoCercano: ruidoso,
                                         discoLejano: seguimiento.discoLejano, cadera: seguimiento.cadera)

        #expect(try evaluar(seguimiento).validacion.veredicto == .valido)
    }

    @Test("Una barra que sigue bajando despacio en el pecho no está quieta")
    func hundiendose() throws {
        // En 1.5 s baja un 8% del recorrido: nunca está quieta el segundo entero.
        let barra = [Sintetico.Tramo(1.0, 1, 1), Sintetico.Tramo(1.2, 1, 0.08), Sintetico.Tramo(1.5, 0.08, 0),
                     Sintetico.Tramo(1.0, 0, 1), Sintetico.Tramo(1.5, 1, 1)]

        let medicion = try #require(try evaluar(Sintetico.banca(barra)).pausa)

        #expect(medicion.duracion < 1.0, "duración = \(medicion.duracion)")
    }
}

@MainActor
@Suite("Banca por seguimiento: descenso al empujar")
struct DescensoDeBancaTests {

    @Test("Si bajan los dos lados al empujar es nulo y se informa cuánto")
    func bajanLosDos() throws {
        let evaluacion = try evaluar(Sintetico.banca(Sintetico.conDescenso(0.25)))

        guard case .noCumple(.descensoEnLaSubida(let caida, _)) = estado(.descensoEnLaSubida, evaluacion) else {
            Issue.record("Se esperaba .descensoEnLaSubida")
            return
        }
        #expect(abs(caida - 0.25) < 0.04, "caída = \(caida)")
        #expect(evaluacion.validacion.veredicto == .nulo)
    }

    @Test("Alcanza con que baje UN lado: solo el lejano")
    func bajaSoloElLejano() throws {
        let parejo = [Sintetico.Tramo(1.0, 1, 1), Sintetico.Tramo(1.2, 1, 0), Sintetico.Tramo(1.5, 0, 0),
                      Sintetico.Tramo(0.6, 0, 0.55), Sintetico.Tramo(0.6, 0.55, 0.65), Sintetico.Tramo(0.8, 0.65, 1), Sintetico.Tramo(1.0, 1, 1)]
        let evaluacion = try evaluar(Sintetico.banca(parejo, barraLejana: Sintetico.conDescenso(0.2)))

        guard case .noCumple(.descensoEnLaSubida(_, let ladoLejano)) = estado(.descensoEnLaSubida, evaluacion) else {
            Issue.record("Se esperaba .descensoEnLaSubida")
            return
        }
        #expect(ladoLejano)
        #expect(try #require(evaluacion.descensoCercano).caida < 0.01)
    }

    @Test("Alcanza con que baje UN lado: solo el cercano")
    func bajaSoloElCercano() throws {
        let evaluacion = try evaluar(Sintetico.banca(Sintetico.conDescenso(0.2), barraLejana: Sintetico.conDescenso(0)))

        guard case .noCumple(.descensoEnLaSubida(_, let ladoLejano)) = estado(.descensoEnLaSubida, evaluacion) else {
            Issue.record("Se esperaba .descensoEnLaSubida")
            return
        }
        #expect(!ladoLejano)
    }

    @Test("Un retroceso del 3% está dentro de la tolerancia")
    func retrocesoMinimo() throws {
        #expect(try estado(.descensoEnLaSubida, evaluar(Sintetico.banca(Sintetico.conDescenso(0.03)))) == .cumple)
    }

    @Test("Bajar la barra después de bloquear (acomodarla o guardarla) no es descender al empujar")
    func despuesDelBloqueo() throws {
        let barra = Sintetico.repeticion(pausa: 1.5) + [Sintetico.Tramo(0.8, 1, 0.5), Sintetico.Tramo(0.5, 0.5, 0.5)]

        #expect(try estado(.descensoEnLaSubida, evaluar(Sintetico.banca(barra))) == .cumple)
    }

    @Test("Sin disco lejano y sin descenso en el cercano: no evaluable, y el intento queda incompleto")
    func sinDiscoLejano() throws {
        var seguimiento = Sintetico.banca(Sintetico.repeticion(pausa: 1.5))
        seguimiento.discoLejano = []

        let evaluacion = try evaluar(seguimiento)

        #expect(estado(.descensoEnLaSubida, evaluacion) == .noEvaluable)
        #expect(evaluacion.validacion.veredicto == .incompleto)
        #expect(!evaluacion.validacion.esValido)
    }

    @Test("Sin disco lejano, un descenso del cercano igual anula")
    func sinDiscoLejanoPeroBaja() throws {
        var seguimiento = Sintetico.banca(Sintetico.conDescenso(0.25))
        seguimiento.discoLejano = []

        #expect(try evaluar(seguimiento).validacion.veredicto == .nulo)
    }

    @Test("Un disco lejano que casi no se mueve (seguidor pegado a otra cosa) no sirve para decir que cumple")
    func discoLejanoClavado() throws {
        var seguimiento = Sintetico.banca(Sintetico.repeticion(pausa: 1.5))
        seguimiento.discoLejano = seguimiento.discoLejano.map {
            PosicionSeguida(tiempo: $0.tiempo, centroX: $0.centroX, centroY: 0.48, ancho: $0.ancho, alto: $0.alto, confianza: $0.confianza)
        }

        #expect(try estado(.descensoEnLaSubida, evaluar(seguimiento)) == .noEvaluable)
    }
}

@MainActor
@Suite("Banca por seguimiento: glúteos")
struct GluteosDeBancaTests {

    // Con una pausa de 1.5 s: bloqueo hasta 1.0, fondo de 2.2 a 3.7, bloqueo final desde 4.7.
    private func banca(cadera: @escaping (TimeInterval) -> Double) -> SeguimientoDeBanca {
        Sintetico.banca(Sintetico.repeticion(pausa: 1.5), subidaDeCadera: cadera)
    }

    private func escalon(_ altura: Double, entre rango: ClosedRange<TimeInterval>) -> (TimeInterval) -> Double {
        { rango.contains($0) ? altura : 0 }
    }

    @Test("Despegar la cadera al empujar es nulo y se mide en diámetros de disco")
    func despegar() throws {
        let evaluacion = try evaluar(banca(cadera: escalon(0.15, entre: 3.9...4.6)))

        guard case .noCumple(.gluteosDespegados(let subida)) = estado(.gluteosEnBanco, evaluacion) else {
            Issue.record("Se esperaba .gluteosDespegados")
            return
        }
        #expect(abs(subida - 0.15) < 0.01, "subida = \(subida)")
    }

    @Test("Despegarla en el bloqueo final, antes de guardar la barra, también cuenta")
    func enElBloqueoFinal() throws {
        #expect(try evaluar(banca(cadera: escalon(0.15, entre: 5.2...5.7))).validacion.veredicto == .nulo)
    }

    @Test("Acomodarse en el banco antes de bajar la barra no cuenta")
    func acomodarseAntes() throws {
        #expect(try estado(.gluteosEnBanco, evaluar(banca(cadera: escalon(0.3, entre: 0.0...0.4)))) == .cumple)
    }

    @Test("Una subida del 5% del diámetro está dentro de la tolerancia")
    func tolerancia() throws {
        #expect(try estado(.gluteosEnBanco, evaluar(banca(cadera: escalon(0.05, entre: 3.9...4.6)))) == .cumple)
    }

    @Test("Sin cadera marcada: no evaluable y el intento queda incompleto")
    func sinCadera() throws {
        var seguimiento = banca(cadera: { _ in 0 })
        seguimiento.cadera = []

        let evaluacion = try evaluar(seguimiento)

        #expect(estado(.gluteosEnBanco, evaluacion) == .noEvaluable)
        #expect(evaluacion.validacion.veredicto == .incompleto)
    }

    @Test("Si se pierde la cadera a mitad del intento, no se puede afirmar que no la haya despegado")
    func caderaPerdida() throws {
        var seguimiento = banca(cadera: { _ in 0 })
        seguimiento.cadera = seguimiento.cadera.filter { $0.tiempo < 2.5 }

        #expect(try estado(.gluteosEnBanco, evaluar(seguimiento)) == .noEvaluable)
    }

    @Test("Las posiciones con muy poca confianza se descartan")
    func pocaConfianza() throws {
        var seguimiento = banca(cadera: escalon(0.2, entre: 3.9...4.1))
        seguimiento.cadera = seguimiento.cadera.map {
            PosicionSeguida(tiempo: $0.tiempo, centroX: $0.centroX, centroY: $0.centroY, ancho: $0.ancho, alto: $0.alto,
                            confianza: (3.9...4.1).contains($0.tiempo) ? 0.1 : $0.confianza)
        }

        #expect(try estado(.gluteosEnBanco, evaluar(seguimiento)) == .cumple)
    }
}

@MainActor
@Suite("Banca por seguimiento: cuando no se puede analizar")
struct BancaNoAnalizableTests {

    @Test("Si la barra no baja, no hay levantamiento")
    func sinMovimiento() {
        let resultado = evaluarBanca(Sintetico.banca([Sintetico.Tramo(4, 1, 1)]))

        guard case .failure(.segmentacion(.recorridoInsuficiente)) = resultado else {
            Issue.record("Se esperaba recorridoInsuficiente")
            return
        }
    }

    @Test("Si se pierde el disco cercano en plena repetición, no se da un veredicto")
    func discoCercanoPerdido() {
        var seguimiento = Sintetico.banca(Sintetico.repeticion(pausa: 1.5))
        let con = seguimiento.discoCercano.filter { !(2.6...3.4).contains($0.tiempo) }
        seguimiento = SeguimientoDeBanca(diametroDelDisco: seguimiento.diametroDelDisco, discoCercano: con,
                                         discoLejano: seguimiento.discoLejano, cadera: seguimiento.cadera)

        guard case .failure(.senalInterrumpida) = evaluarBanca(seguimiento) else {
            Issue.record("Se esperaba senalInterrumpida")
            return
        }
    }

    @Test("Con la pose sola, la banca queda incompleta: nunca válida")
    func conLaPose() {
        let validacion = validar(.pressBanca, secuencia: [])

        #expect(validacion.veredicto == .incompleto)
        #expect(validacion.nadaSePudoMedir)
    }
}

// MARK: - Datos reales

/// Los cuatro videos con los que se calibró. NO son una validación independiente: comprueban que un cambio no
/// rompa lo que ya funciona.
@MainActor
@Suite("Banca real: los cuatro videos de calibración")
struct BancaRealTests {

    @Test("Pausa clara: válido")
    func pausaClara() throws {
        let evaluacion = try evaluar(DatosRealesBanca.pausaClara)

        #expect(evaluacion.validacion.veredicto == .valido, "\(evaluacion.validacion.reglas)")
        let pausa = try #require(evaluacion.pausa)
        #expect(pausa.duracion >= 1.0 && pausa.duracion < 1.3, "pausa = \(pausa.duracion)")
    }

    @Test("Tocar y subir: nulo solo por la pausa")
    func tocarYSubir() throws {
        let evaluacion = try evaluar(DatosRealesBanca.tocarYSubir)

        #expect(evaluacion.validacion.violaciones.count == 1)
        #expect(try #require(evaluacion.pausa).duracion < 0.3)
        #expect(estado(.descensoEnLaSubida, evaluacion) == .cumple)
        #expect(estado(.gluteosEnBanco, evaluacion) == .cumple)
    }

    @Test("Glúteo levantado, con ayudante en cuadro: nulo por glúteos y por pausa corta")
    func gluteoLevantado() throws {
        let evaluacion = try evaluar(DatosRealesBanca.gluteoLevantado)

        #expect(try #require(evaluacion.cadera).subida > 0.12)
        #expect(estado(.gluteosEnBanco, evaluacion) != .cumple)
        #expect(estado(.pausaEnPecho, evaluacion) != .cumple)
        #expect(estado(.descensoEnLaSubida, evaluacion) == .cumple)
        #expect(evaluacion.validacion.violaciones.count == 2)
    }

    @Test("Descenso a propósito al subir: nulo solo por el descenso, en los dos lados")
    func descensoAlSubir() throws {
        let evaluacion = try evaluar(DatosRealesBanca.descensoAlSubir)

        #expect(evaluacion.validacion.violaciones.count == 1)
        #expect(try #require(evaluacion.descensoCercano).caida > 0.2)
        #expect(try #require(evaluacion.descensoLejano).caida > 0.2)
        #expect(estado(.pausaEnPecho, evaluacion) == .cumple)
        #expect(estado(.gluteosEnBanco, evaluacion) == .cumple)
    }

    @Test("El visor marca el momento de cada falta y dibuja los tres recuadros")
    func visor() throws {
        let modelo = ModeloDeBancaVisual(seguimiento: DatosRealesBanca.gluteoLevantado, duracionDelVideo: 16.57)

        #expect(modelo.marcas.map(\.titulo) == ["Pecho", "Sin pausa", "Glúteos"])
        let gluteos = try #require(modelo.marcas.last)
        #expect(gluteos.tiempo > 11.3 && gluteos.tiempo < 13.5, "t = \(gluteos.tiempo)")
        #expect(modelo.recuadros(en: 5).map(\.objeto) == [.discoCercano, .discoLejano, .cadera])
        #expect(modelo.recuadros(en: 30).isEmpty)
        #expect(!modelo.curva.isEmpty)
        #expect(modelo.resumen.contains("inválido"))
        #expect(modelo.resumen.contains("Barra quieta en el pecho"))
    }
}
