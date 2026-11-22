import Foundation
import Testing
@testable import VARPOWER

/// Las reglas contra posiciones reales detectadas por Vision (ver `DatosReales`).
/// Son los casos que motivaron el rediseño de la regla del rebote.
@Suite("Sentadillas reales")
struct SentadillasRealesTests {

    private let valida = DatosReales.fotogramas(DatosReales.sentadillaValida)
    private let conRebote = DatosReales.fotogramas(DatosReales.sentadillaConRebote)

    /// La regla ANTERIOR: comparaba cuadro contra cuadro, con datos crudos, y miraba todo lo posterior al fondo.
    /// Se conserva acá solo para dejar documentado por qué se reemplazó.
    private func reglaAnteriorDelRebote(_ secuencia: [Fotograma]) -> Bool {
        let serie = extraerSerie(secuencia) { puntoBilateral($0, izquierda: .caderaIzquierda, derecha: .caderaDerecha) }
        guard let fondo = indiceDelExtremo(serie, buscarMinimo: true), let escala = escalaCorporal(secuencia[fondo]) else { return false }
        let tolerancia = escala * 0.03
        for i in (fondo + 1)..<max(fondo + 1, serie.count) {
            guard let anterior = serie[i - 1].punto, let actual = serie[i].punto else { continue }
            if Double(actual.y) < Double(anterior.y) - tolerancia { return true }
        }
        return false
    }

    // MARK: - Sentadilla válida

    @Test("La sentadilla válida lo es, con o sin recorte")
    func validaSinRebote() throws {
        #expect(validarSentadilla(valida).esValido, "sin recorte: \(validarSentadilla(valida).violaciones)")

        let tramo = try segmentar(.sentadilla, secuencia: valida).get()
        #expect(validarSentadilla(recortar(valida, a: tramo)).esValido)
    }

    @Test("La sentadilla válida: el recorte automático encuentra el movimiento y deja afuera el balanceo posterior")
    func validaRecorte() throws {
        let tramo = try segmentar(.sentadilla, secuencia: valida).get()

        #expect(tramo.inicio > 0.2 && tramo.inicio < 0.8, "inicio = \(tramo.inicio)")   // el descenso empieza a los ~0.7 s
        #expect(tramo.fin > 3.0 && tramo.fin < 3.7, "fin = \(tramo.fin)")               // el lockout es a los ~3.2 s
        #expect(abs(tramo.tiempoDelExtremo - 1.74) < 0.3)
        #expect(tramo.repeticionesDetectadas == 1)
        #expect(tramo.ascensoCompleto)
    }

    @Test("La sentadilla válida deja un margen amplio frente al límite del rebote")
    func validaMargen() throws {
        let medicion = try #require(medirReboteDeLaCadera(valida))

        #expect(medicion.peorCaida < 0.02, "peor caída = \(medicion.peorCaida)")   // límite: 0.05
    }

    // MARK: - Sentadilla con rebote

    @Test("El rebote real se detecta, con o sin recorte")
    func reboteReal() throws {
        #expect(validarSentadilla(conRebote).violaciones.contains(.reboteEnFondo))

        let tramo = try segmentar(.sentadilla, secuencia: conRebote).get()
        #expect(validarSentadilla(recortar(conRebote, a: tramo)).violaciones.contains(.reboteEnFondo))
    }

    @Test("El rebote real baja mucho más que el límite, y ocurre cuando el atleta ya había subido")
    func reboteMedicion() throws {
        let medicion = try #require(medirReboteDeLaCadera(conRebote))

        #expect(medicion.peorCaida > 0.15 && medicion.peorCaida < 0.30, "peor caída = \(medicion.peorCaida)")   // límite: 0.05
        #expect(abs(medicion.tiempoDelFondo - 0.92) < 0.3)
        #expect(abs(medicion.tiempoDeLaCaida - 2.29) < 0.4)   // la cadera vuelve a bajar a los ~2.3 s
    }

    @Test("La sentadilla con rebote sí llegó a la profundidad: el error es solo el rebote")
    func reboteConProfundidad() {
        #expect(verificarProfundidad(conRebote) == nil)
        #expect(validarSentadilla(conRebote).violaciones == [.reboteEnFondo])
    }

    // MARK: - Por qué se cambió la regla

    @Test("La regla anterior fallaba en los dos videos: falso rebote en el válido y rebote real sin detectar")
    func laReglaAnteriorFallaba() throws {
        // Falso positivo: el video válido sin recortar se marcaba como rebote.
        #expect(reglaAnteriorDelRebote(valida), "La regla anterior debía marcar (mal) el video válido sin recorte")

        // Falso negativo: el rebote real es una bajada lenta y gradual, nunca llega al 3% entre dos cuadros.
        let tramo = try segmentar(.sentadilla, secuencia: conRebote).get()
        #expect(!reglaAnteriorDelRebote(recortar(conRebote, a: tramo)), "La regla anterior debía pasar por alto el rebote real")
    }
}
