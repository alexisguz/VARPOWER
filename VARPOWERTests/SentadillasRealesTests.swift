import Foundation
import Testing
@testable import VARPOWER

@Suite("Sentadillas reales")
struct SentadillasRealesTests {

    private let valida = DatosReales.fotogramas(DatosReales.sentadillaValida)
    private let conRebote = DatosReales.fotogramas(DatosReales.sentadillaConRebote)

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

    @Test("La sentadilla válida lo es, con o sin recorte")
    func validaSinRebote() throws {
        #expect(validarSentadilla(valida).esValido, "sin recorte: \(validarSentadilla(valida).violaciones)")

        let tramo = try segmentar(.sentadilla, secuencia: valida).get()
        #expect(validarSentadilla(recortar(valida, a: tramo)).esValido)
    }

    @Test("La sentadilla válida: el recorte automático encuentra el movimiento y deja afuera el balanceo posterior")
    func validaRecorte() throws {
        let tramo = try segmentar(.sentadilla, secuencia: valida).get()

        #expect(tramo.inicio > 0.2 && tramo.inicio < 0.8, "inicio = \(tramo.inicio)")
        #expect(tramo.fin > 3.0 && tramo.fin < 3.7, "fin = \(tramo.fin)")
        #expect(abs(tramo.tiempoDelExtremo - 1.74) < 0.3)
        #expect(tramo.repeticionesDetectadas == 1)
        #expect(tramo.ascensoCompleto)
    }

    @Test("La sentadilla válida deja un margen amplio frente al límite del rebote")
    func validaMargen() throws {
        let medicion = try #require(medirReboteDeLaCadera(valida))

        #expect(medicion.peorCaida < 0.02, "peor caída = \(medicion.peorCaida)")
    }

    @Test("El rebote real se detecta, con o sin recorte")
    func reboteReal() throws {
        #expect(validarSentadilla(conRebote).violaciones.contains(.reboteEnFondo))

        let tramo = try segmentar(.sentadilla, secuencia: conRebote).get()
        #expect(validarSentadilla(recortar(conRebote, a: tramo)).violaciones.contains(.reboteEnFondo))
    }

    @Test("El rebote real baja mucho más que el límite, y ocurre cuando el atleta ya había subido")
    func reboteMedicion() throws {
        let medicion = try #require(medirReboteDeLaCadera(conRebote))

        #expect(medicion.peorCaida > 0.15 && medicion.peorCaida < 0.30, "peor caída = \(medicion.peorCaida)")
        #expect(abs(medicion.tiempoDelFondo - 0.92) < 0.3)
        #expect(abs(medicion.tiempoDeLaCaida - 2.29) < 0.4)
    }

    @Test("La sentadilla con rebote sí llegó a la profundidad: el error es solo el rebote")
    func reboteConProfundidad() {
        #expect(verificarProfundidad(conRebote) == nil)
        #expect(validarSentadilla(conRebote).violaciones == [.reboteEnFondo])
    }

    @Test("La regla anterior fallaba en los dos videos: falso rebote en el válido y rebote real sin detectar")
    func laReglaAnteriorFallaba() throws {
        #expect(reglaAnteriorDelRebote(valida), "La regla anterior debía marcar (mal) el video válido sin recorte")

        let tramo = try segmentar(.sentadilla, secuencia: conRebote).get()
        #expect(!reglaAnteriorDelRebote(recortar(conRebote, a: tramo)), "La regla anterior debía pasar por alto el rebote real")
    }
}
