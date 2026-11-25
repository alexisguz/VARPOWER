import CoreGraphics
import Foundation
import Testing
@testable import VARPOWER

/// Generador de curvas de altura (en escalas corporales) y de fotogramas sintéticos.
/// Cada fase interpola con coseno (arranque y frenada suaves, como un movimiento real).
private struct Fase {
    let duracion: TimeInterval
    let desde: Double
    let hasta: Double
}

private enum Curva {
    static let fps = 30.0

    /// Ruido determinista en [-1, 1], para que los tests sean reproducibles.
    static func ruido(_ indice: Int) -> Double {
        let x = sin(Double(indice) * 12.9898) * 43758.5453
        return (x - x.rounded(.down)) * 2 - 1
    }

    static func muestras(_ fases: [Fase], ruido amplitud: Double = 0) -> [MuestraDeAltura] {
        var resultado: [MuestraDeAltura] = []
        var inicio = 0.0
        var indice = 0
        for fase in fases {
            let cuadros = Int((fase.duracion * fps).rounded())
            for k in 0..<cuadros {
                let fraccion = Double(k) / Double(cuadros)
                let base = fase.desde + (fase.hasta - fase.desde) * 0.5 * (1 - cos(.pi * fraccion))
                resultado.append(MuestraDeAltura(timestamp: inicio + Double(k) / fps, altura: base + ruido(indice) * amplitud))
                indice += 1
            }
            inicio += fase.duracion
        }
        return resultado
    }
}

@Suite("Segmentación del intento")
struct SegmentacionDeIntentoTests {

    /// Sentadilla: 2 s de pie, baja 1.5 s, pausa 0.3 s, sube 1.2 s, 2 s de pie. De pie = 2.0, fondo = 1.0.
    /// Descenso: 2.0 a 3.5 s. Fondo: 3.5 a 3.8 s. Ascenso: 3.8 a 5.0 s.
    private func sentadilla(ruido: Double = 0, alFinal: [Fase] = [Fase(duracion: 2, desde: 2, hasta: 2)]) -> [MuestraDeAltura] {
        Curva.muestras([
            Fase(duracion: 2.0, desde: 2.0, hasta: 2.0),
            Fase(duracion: 1.5, desde: 2.0, hasta: 1.0),
            Fase(duracion: 0.3, desde: 1.0, hasta: 1.0),
            Fase(duracion: 1.2, desde: 1.0, hasta: 2.0)
        ] + alFinal, ruido: ruido)
    }

    private func segmento(_ resultado: Result<SegmentoDeIntento, ErrorDeSegmentacion>) throws -> SegmentoDeIntento {
        try resultado.get()
    }

    // MARK: - Casos normales

    @Test("Una sentadilla limpia se recorta entre el inicio del descenso y el fin del ascenso")
    func sentadillaLimpia() throws {
        let s = try segmento(segmentarIntento(sentadilla(), extremo: .minimo))

        #expect(s.inicio > 1.7 && s.inicio < 2.3, "inicio = \(s.inicio)")   // el descenso empieza en 2.0 s
        #expect(s.fin > 4.8 && s.fin < 5.4, "fin = \(s.fin)")               // el ascenso termina en 5.0 s
        #expect(s.tiempoDelExtremo > 3.4 && s.tiempoDelExtremo < 3.9)
        #expect(abs(s.recorrido - 1.0) < 0.05)
        #expect(s.ascensoCompleto)
        #expect(s.repeticionesDetectadas == 1)
    }

    @Test("El temblor de Vision no mueve el recorte")
    func conTemblor() throws {
        let s = try segmento(segmentarIntento(sentadilla(ruido: 0.02), extremo: .minimo))

        #expect(s.inicio > 1.7 && s.inicio < 2.4, "inicio = \(s.inicio)")
        #expect(s.fin > 4.7 && s.fin < 5.5, "fin = \(s.fin)")
        #expect(s.repeticionesDetectadas == 1)
    }

    @Test("Un cuadro suelto con un error grande de Vision se ignora")
    func cuadroConError() throws {
        var curva = sentadilla()
        let indice = curva.firstIndex { $0.timestamp >= 4.0 }!
        curva[indice] = MuestraDeAltura(timestamp: curva[indice].timestamp, altura: -3)   // salto imposible
        let limpia = try segmento(segmentarIntento(sentadilla(), extremo: .minimo))

        let conError = try segmento(segmentarIntento(curva, extremo: .minimo))

        #expect(abs(conError.inicio - limpia.inicio) < 0.1)
        #expect(abs(conError.fin - limpia.fin) < 0.1)
        #expect(abs(conError.tiempoDelExtremo - limpia.tiempoDelExtremo) < 0.1)
    }

    @Test("Lo que pasa después de ponerse de pie queda afuera del recorte")
    func descartaLoPosterior() throws {
        // Después del lockout, el atleta se agacha rápido a soltar el peso (baja a 1.6 en 0.25 s).
        let curva = sentadilla(alFinal: [
            Fase(duracion: 0.5, desde: 2, hasta: 2),
            Fase(duracion: 0.25, desde: 2, hasta: 1.6),
            Fase(duracion: 0.5, desde: 1.6, hasta: 1.6),
            Fase(duracion: 0.6, desde: 1.6, hasta: 2)
        ])

        let s = try segmento(segmentarIntento(curva, extremo: .minimo))

        #expect(s.fin < 5.5, "El recorte debe terminar en el lockout (5.0 s), no incluir la agachada: fin = \(s.fin)")
        #expect(s.repeticionesDetectadas == 1)
    }

    @Test("Lo que pasa antes de empezar queda afuera del recorte")
    func descartaLoAnterior() throws {
        // 4 s previos: el atleta se acomoda moviendo la cadera un poco, sin llegar a bajar de verdad.
        let previo = Curva.muestras([
            Fase(duracion: 1.5, desde: 2.0, hasta: 1.85),
            Fase(duracion: 1.5, desde: 1.85, hasta: 2.0),
            Fase(duracion: 1.0, desde: 2.0, hasta: 2.0)
        ])
        let desplazo = previo.last!.timestamp + 1 / Curva.fps
        let resto = sentadilla().map { MuestraDeAltura(timestamp: $0.timestamp + desplazo, altura: $0.altura) }

        let s = try segmento(segmentarIntento(previo + resto, extremo: .minimo))

        #expect(s.inicio > desplazo + 1.7, "inicio = \(s.inicio), el descenso real empieza en \(desplazo + 2.0)")
    }

    @Test("El resultado no depende del tamaño del atleta en el cuadro")
    func independienteDeLaEscala() throws {
        // El mismo movimiento filmado de cerca (escala 0.3) y de lejos (la mitad de tamaño y de altura en el cuadro).
        let cerca = try segmentar(.sentadilla, secuencia: sentadillaComoFotogramas(sentadilla(), tamaño: 1)).get()
        let lejos = try segmentar(.sentadilla, secuencia: sentadillaComoFotogramas(sentadilla(), tamaño: 0.5)).get()

        #expect(abs(cerca.inicio - lejos.inicio) < 0.05)
        #expect(abs(cerca.fin - lejos.fin) < 0.05)
        #expect(abs(cerca.recorrido - lejos.recorrido) < 0.01)
    }

    // MARK: - Casos que se rechazan

    @Test("Si el atleta casi no se mueve, no hay levantamiento")
    func sinMovimiento() {
        let quieto = Curva.muestras([Fase(duracion: 5, desde: 2, hasta: 2)], ruido: 0.02)

        #expect(segmentarIntento(quieto, extremo: .minimo) == .failure(.recorridoInsuficiente))
    }

    @Test("Con pocas muestras se informa datos insuficientes")
    func pocasMuestras() {
        let pocas = Array(sentadilla().prefix(3))

        #expect(segmentarIntento(pocas, extremo: .minimo) == .failure(.datosInsuficientes))
        #expect(segmentarIntento([], extremo: .minimo) == .failure(.datosInsuficientes))
    }

    @Test("Si el video termina en pleno ascenso se rechaza")
    func videoCortadoEnElAscenso() {
        // Sube solo hasta 1.5 (50% del recorrido) y el video termina.
        let cortado = Curva.muestras([
            Fase(duracion: 2.0, desde: 2.0, hasta: 2.0),
            Fase(duracion: 1.5, desde: 2.0, hasta: 1.0),
            Fase(duracion: 0.3, desde: 1.0, hasta: 1.0),
            Fase(duracion: 0.6, desde: 1.0, hasta: 1.5)
        ])

        #expect(segmentarIntento(cortado, extremo: .minimo) == .failure(.ascensoIncompleto))
    }

    @Test("Si recupera entre el 70% y el 85% del recorrido se acepta, marcando el ascenso como parcial")
    func ascensoParcial() throws {
        // Termina de pie en 1.80 en vez de 2.0: recuperó el 80% del recorrido.
        let casi = Curva.muestras([
            Fase(duracion: 2.0, desde: 2.0, hasta: 2.0),
            Fase(duracion: 1.5, desde: 2.0, hasta: 1.0),
            Fase(duracion: 0.3, desde: 1.0, hasta: 1.0),
            Fase(duracion: 1.2, desde: 1.0, hasta: 1.80),
            Fase(duracion: 1.5, desde: 1.80, hasta: 1.80)
        ])

        let s = try segmento(segmentarIntento(casi, extremo: .minimo))

        #expect(!s.ascensoCompleto)
    }

    @Test("Terminar unos centímetros distinto de como empezó (hasta el 15%) sigue siendo un levantamiento completo")
    func finAsimetrico() throws {
        // Empieza de pie en 2.0 y termina en 1.88: recuperó el 88%, que es normal (nunca se vuelve al mismo punto exacto).
        let curva = Curva.muestras([
            Fase(duracion: 2.0, desde: 2.0, hasta: 2.0),
            Fase(duracion: 1.5, desde: 2.0, hasta: 1.0),
            Fase(duracion: 0.3, desde: 1.0, hasta: 1.0),
            Fase(duracion: 1.2, desde: 1.0, hasta: 1.88),
            Fase(duracion: 2.0, desde: 1.88, hasta: 1.88)
        ])

        let s = try segmento(segmentarIntento(curva, extremo: .minimo))

        #expect(s.ascensoCompleto)
        #expect(s.fin > 4.7 && s.fin < 5.4, "fin = \(s.fin)")   // llega arriba a los ~5.0 s y se queda ahí
    }

    // MARK: - Qué extremo es el del levantamiento

    @Test("Un fondo al final del video (el atleta se agacha y termina ahí) no se confunde con el levantamiento")
    func fondoEnElBorde() throws {
        // Una sentadilla completa (2.0 a 5.0 s) y, al final, el atleta se agacha MÁS profundo (0.4) y el video termina.
        let curva = sentadilla(alFinal: [
            Fase(duracion: 1.0, desde: 2, hasta: 2),
            Fase(duracion: 1.0, desde: 2, hasta: 0.4)
        ])

        let s = try segmento(segmentarIntento(curva, extremo: .minimo))

        #expect(s.tiempoDelExtremo > 3.4 && s.tiempoDelExtremo < 3.9, "El fondo debe ser el de la sentadilla (3.5 s), no el del borde: \(s.tiempoDelExtremo)")
        #expect(s.fin < 5.5)
    }

    @Test("Un pico en el borde del video (el atleta festeja saltando) no se confunde con el lockout")
    func picoEnElBorde() throws {
        // Peso muerto: de pie (3.0) caminando hacia la barra, se agacha al piso (1.0), sube lento al lockout (2.0),
        // baja la barra, y al final salta (el punto más alto de todo el video, 3.4) justo antes de que termine.
        let curva = Curva.muestras([
            Fase(duracion: 1.0, desde: 3.0, hasta: 3.0),
            Fase(duracion: 1.0, desde: 3.0, hasta: 1.0),
            Fase(duracion: 1.0, desde: 1.0, hasta: 1.0),
            Fase(duracion: 2.5, desde: 1.0, hasta: 2.0),    // el tirón: de 3.0 s a 5.5 s
            Fase(duracion: 1.5, desde: 2.0, hasta: 2.0),    // lockout sostenido: de 5.5 s a 7.0 s
            Fase(duracion: 1.0, desde: 2.0, hasta: 1.0),    // baja la barra al piso: de 7.0 s a 8.0 s
            Fase(duracion: 0.5, desde: 1.0, hasta: 1.0),
            Fase(duracion: 0.5, desde: 1.0, hasta: 3.4)     // se para y salta (8.5 s a 9.0 s)
        ])

        let s = try segmento(segmentarIntento(curva, extremo: .maximo))

        #expect(s.tiempoDelExtremo > 5.0 && s.tiempoDelExtremo < 7.1, "El pico debe ser el lockout (5.5 a 7.0 s), no el salto del final: \(s.tiempoDelExtremo)")
        #expect(s.fin > 7.8 && s.fin < 8.6, "fin = \(s.fin)")   // la barra vuelve al piso hacia los 8.0 s
        #expect(s.repeticionesDetectadas == 1)
    }

    @Test("El peso muerto termina cuando la barra vuelve al piso, aunque quede unos centímetros distinta")
    func pesoMuertoTerminaEnElPiso() throws {
        // La barra arranca en 1.0 y al bajarla queda en 1.12 (el 11% del recorrido de 1.0).
        let curva = Curva.muestras([
            Fase(duracion: 1.0, desde: 1.0, hasta: 1.0),
            Fase(duracion: 1.5, desde: 1.0, hasta: 2.0),
            Fase(duracion: 1.0, desde: 2.0, hasta: 2.0),
            Fase(duracion: 1.0, desde: 2.0, hasta: 1.12),
            Fase(duracion: 1.5, desde: 1.12, hasta: 1.12)
        ])

        let s = try segmento(segmentarIntento(curva, extremo: .maximo))

        #expect(s.ascensoCompleto)
        #expect(s.fin > 4.4 && s.fin < 5.2, "fin = \(s.fin)")   // vuelve a la altura final a los ~4.5 s
    }

    @Test("Una micro-oscilación dentro del mismo fondo no cuenta como otra repetición")
    func microOscilacion() throws {
        // Pausa larga en el fondo con temblor fuerte (±0.04): hay varios mínimos locales, pero es UNA repetición.
        let curva = Curva.muestras([
            Fase(duracion: 1.0, desde: 2, hasta: 2), Fase(duracion: 1.5, desde: 2, hasta: 1),
            Fase(duracion: 2.0, desde: 1, hasta: 1), Fase(duracion: 1.2, desde: 1, hasta: 2),
            Fase(duracion: 1.0, desde: 2, hasta: 2)
        ], ruido: 0.04)

        #expect(try segmento(segmentarIntento(curva, extremo: .minimo)).repeticionesDetectadas == 1)
    }

    // MARK: - Hueco en la señal

    @Test("Con la señal continua el hueco es del tamaño de un cuadro")
    func sinHueco() throws {
        let s = try segmento(segmentarIntento(sentadilla(), extremo: .minimo))

        #expect(s.huecoMaximoDeLaSenal < 0.05)
    }

    @Test("Si la señal se pierde durante el movimiento, se informa el hueco")
    func conHueco() throws {
        // Se quitan las muestras entre 3.0 s y 4.0 s (justo en el fondo y la subida).
        let conHueco = sentadilla().filter { $0.timestamp < 3.0 || $0.timestamp > 4.0 }

        let s = try segmento(segmentarIntento(conHueco, extremo: .minimo))

        #expect(abs(s.huecoMaximoDeLaSenal - 1.0) < 0.1, "hueco = \(s.huecoMaximoDeLaSenal)")
    }

    // MARK: - Varias repeticiones

    @Test("Con varias repeticiones se analiza la de mayor recorrido y se avisa de cuántas hubo")
    func variasRepeticiones() throws {
        func repeticion(fondo: Double) -> [Fase] {
            [Fase(duracion: 1.0, desde: 2, hasta: 2),
             Fase(duracion: 1.2, desde: 2, hasta: fondo),
             Fase(duracion: 1.2, desde: fondo, hasta: 2)]
        }
        // Fondos: 1.3, 0.9 (la más profunda), 1.2. La segunda ocurre entre 4.4 s y 6.8 s.
        let curva = Curva.muestras(repeticion(fondo: 1.3) + repeticion(fondo: 0.9) + repeticion(fondo: 1.2) + [Fase(duracion: 1, desde: 2, hasta: 2)])

        let s = try segmento(segmentarIntento(curva, extremo: .minimo))

        #expect(s.repeticionesDetectadas == 3)
        #expect(abs(s.tiempoDelExtremo - 5.6) < 0.3, "extremo = \(s.tiempoDelExtremo)")   // fondo de la segunda: 3.4 + 1.0 + 1.2
        #expect(s.inicio > 4.0 && s.fin < 7.2, "tramo = \(s.inicio)...\(s.fin)")
    }

    @Test("Un movimiento a medias (menos del 60% del recorrido de la más profunda) no cuenta como repetición")
    func mediaRepeticionNoCuenta() throws {
        func repeticion(fondo: Double) -> [Fase] {
            [Fase(duracion: 1.0, desde: 2, hasta: 2), Fase(duracion: 1.2, desde: 2, hasta: fondo), Fase(duracion: 1.2, desde: fondo, hasta: 2)]
        }
        // Fondos 1.4 (50% del recorrido de la profunda) y 0.8: solo la segunda cuenta.
        let curva = Curva.muestras(repeticion(fondo: 1.4) + repeticion(fondo: 0.8) + [Fase(duracion: 1, desde: 2, hasta: 2)])

        #expect(try segmento(segmentarIntento(curva, extremo: .minimo)).repeticionesDetectadas == 1)
    }

    // MARK: - Rango manual

    @Test("Con un rango manual solo se busca dentro del rango")
    func conRango() throws {
        // Dos sentadillas separadas: la primera poco profunda (fondo 1.4), la segunda profunda (fondo 0.8).
        func repeticion(fondo: Double) -> [Fase] {
            [Fase(duracion: 1.0, desde: 2, hasta: 2), Fase(duracion: 1.2, desde: 2, hasta: fondo), Fase(duracion: 1.2, desde: fondo, hasta: 2)]
        }
        let curva = Curva.muestras(repeticion(fondo: 1.4) + repeticion(fondo: 0.8) + [Fase(duracion: 1, desde: 2, hasta: 2)])

        let sinRango = try segmento(segmentarIntento(curva, extremo: .minimo))
        let soloLaPrimera = try segmento(segmentarIntento(curva, extremo: .minimo, rango: 0...3.4))

        #expect(sinRango.tiempoDelExtremo > 4.0)       // la profunda, la segunda
        #expect(soloLaPrimera.tiempoDelExtremo < 3.4)  // dentro del rango pedido
    }

    // MARK: - Los otros levantamientos

    @Test("Peso muerto: el recorte sigue el pico de la cadera e incluye la vuelta al piso")
    func pesoMuerto() throws {
        // Cadera en 1.0 en el piso, sube a 2.0 en 1.5 s, sostiene 0.5 s y baja en 1.2 s. Ascenso: 1.5 a 3.0 s.
        let curva = Curva.muestras([
            Fase(duracion: 1.5, desde: 1.0, hasta: 1.0),
            Fase(duracion: 1.5, desde: 1.0, hasta: 2.0),
            Fase(duracion: 0.5, desde: 2.0, hasta: 2.0),
            Fase(duracion: 1.2, desde: 2.0, hasta: 1.0),
            Fase(duracion: 1.5, desde: 1.0, hasta: 1.0)
        ])

        let s = try segmento(segmentarIntento(curva, extremo: .maximo))

        #expect(s.inicio > 1.4 && s.inicio < 2.0, "inicio = \(s.inicio)")
        #expect(s.fin > 4.4 && s.fin < 5.1, "fin = \(s.fin)")        // la barra vuelve al piso en 4.7 s
        #expect(abs(s.tiempoDelExtremo - 3.3) < 0.5)
    }

    // MARK: - Sobre fotogramas reales del motor

    private func fotogramas(_ curva: [MuestraDeAltura], punto: (Double) -> [NombreArticulacion: CGPoint]) -> [Fotograma] {
        curva.map { muestra in
            let puntos = punto(muestra.altura)
            return Fotograma(timestamp: muestra.timestamp, puntos: puntos, confianzas: puntos.mapValues { _ in 0.9 })
        }
    }

    /// Cadera a `altura * 0.3`, hombros 0.3 más arriba (escala 0.3) y rodillas fijas en 0.45.
    /// `tamaño` achica todo el cuerpo por igual (atleta más lejos de la cámara).
    private func sentadillaComoFotogramas(_ curva: [MuestraDeAltura], tamaño: Double = 1) -> [Fotograma] {
        fotogramas(curva) { altura in
            let cadera = altura * 0.3 * tamaño
            let escala = 0.3 * tamaño
            return [
                .caderaIzquierda: CGPoint(x: 0.48, y: cadera), .caderaDerecha: CGPoint(x: 0.52, y: cadera),
                .hombroIzquierdo: CGPoint(x: 0.48, y: cadera + escala), .hombroDerecho: CGPoint(x: 0.52, y: cadera + escala),
                .rodillaIzquierda: CGPoint(x: 0.48, y: 0.45 * tamaño), .rodillaDerecha: CGPoint(x: 0.52, y: 0.45 * tamaño)
            ]
        }
    }

    @Test("Press de banca: se sigue la barra")
    func pressBanca() throws {
        // Barra en 3.0 (brazos extendidos), baja al pecho (2.0) en 1.2 s, pausa 0.5 s y sube en 1.0 s.
        let barra = Curva.muestras([
            Fase(duracion: 1.5, desde: 3.0, hasta: 3.0),
            Fase(duracion: 1.2, desde: 3.0, hasta: 2.0),
            Fase(duracion: 0.5, desde: 2.0, hasta: 2.0),
            Fase(duracion: 1.0, desde: 2.0, hasta: 3.0),
            Fase(duracion: 1.5, desde: 3.0, hasta: 3.0)
        ])
        let secuencia = fotogramas(barra) { altura in
            [.caderaIzquierda: CGPoint(x: 0.3, y: 0.2), .caderaDerecha: CGPoint(x: 0.3, y: 0.2),
             .hombroIzquierdo: CGPoint(x: 0.3, y: 0.5), .hombroDerecho: CGPoint(x: 0.3, y: 0.5),   // escala 0.3
             .muñecaIzquierda: CGPoint(x: 0.3, y: altura * 0.3), .muñecaDerecha: CGPoint(x: 0.3, y: altura * 0.3)]
        }

        let s = try segmentar(.pressBanca, secuencia: secuencia).get()

        #expect(s.inicio > 1.3 && s.inicio < 1.9, "inicio = \(s.inicio)")
        #expect(s.fin > 4.0 && s.fin < 4.6, "fin = \(s.fin)")   // la barra vuelve arriba en 4.2 s
    }

    @Test("Sin hombros no se puede medir la escala corporal")
    func sinEscala() {
        let soloCadera = Curva.muestras([Fase(duracion: 3, desde: 2, hasta: 1)]).map {
            Fotograma(timestamp: $0.timestamp, puntos: [.caderaIzquierda: CGPoint(x: 0.5, y: $0.altura)], confianzas: [.caderaIzquierda: 0.9])
        }

        #expect(segmentar(.sentadilla, secuencia: soloCadera) == .failure(.datosInsuficientes))
    }

    @Test("Recortar deja solo los fotogramas del segmento")
    func recortarFotogramas() throws {
        let secuencia = sentadillaComoFotogramas(sentadilla())
        let s = try segmentar(.sentadilla, secuencia: secuencia).get()

        let recortados = recortar(secuencia, a: s)

        #expect(recortados.count < secuencia.count)
        #expect(recortados.first!.timestamp >= s.inicio)
        #expect(recortados.last!.timestamp <= s.fin)
    }

    @Test("Regresión: el movimiento posterior al lockout no se marca como rebote, con o sin recorte")
    func regresionFalsoRebote() throws {
        // Caso real: el video seguía después del lockout (el atleta se agacha a soltar el peso).
        // Antes se marcaba como "rebote en el fondo"; la regla ahora solo mira el ascenso.
        let curva = sentadilla(alFinal: [
            Fase(duracion: 0.5, desde: 2, hasta: 2),
            Fase(duracion: 0.25, desde: 2, hasta: 1.6),   // se agacha rápido a soltar el peso
            Fase(duracion: 0.5, desde: 1.6, hasta: 1.6),
            Fase(duracion: 0.6, desde: 1.6, hasta: 2)
        ])
        let secuencia = sentadillaComoFotogramas(curva)

        let sinRecorte = validarSentadilla(secuencia)
        let s = try segmentar(.sentadilla, secuencia: secuencia).get()
        let conRecorte = validarSentadilla(recortar(secuencia, a: s))

        #expect(sinRecorte.esValido, "Sin recorte debería ser válida: \(sinRecorte.violaciones)")
        #expect(conRecorte.esValido, "Con recorte debería ser válida: \(conRecorte.violaciones)")
    }
}
