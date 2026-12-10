import CoreGraphics
import Testing
@testable import VARPOWER

@MainActor
struct EncuadreDelAtletaTests {
    private func fotograma(_ articulaciones: [NombreArticulacion], en punto: CGPoint = CGPoint(x: 0.5, y: 0.5),
                           confianza: Double = 0.9) -> Fotograma {
        Fotograma(timestamp: 0,
                  puntos: Dictionary(uniqueKeysWithValues: articulaciones.map { ($0, punto) }),
                  confianzas: Dictionary(uniqueKeysWithValues: articulaciones.map { ($0, confianza) }))
    }

    private let ladoIzquierdo: [NombreArticulacion] = [.hombroIzquierdo, .caderaIzquierda, .rodillaIzquierda, .tobilloIzquierdo]

    @Test func alcanzaConUnLadoDelCuerpo() {
        #expect(EncuadreDelAtleta.evaluar(fotograma(ladoIzquierdo), tipo: .sentadilla) == .completo)
    }

    @Test func diceQueParteFalta() {
        let sinTobillos = Array(ladoIzquierdo.dropLast())
        #expect(EncuadreDelAtleta.evaluar(fotograma(sinTobillos), tipo: .sentadilla) == .faltan([.tobillos]))
    }

    @Test func pesoMuertoAdemasNecesitaLasMuñecas() {
        #expect(EncuadreDelAtleta.evaluar(fotograma(ladoIzquierdo), tipo: .pesoMuerto) == .faltan([.muñecas]))
    }

    @Test func conPocaConfianzaNoCuenta() {
        #expect(EncuadreDelAtleta.evaluar(fotograma(ladoIzquierdo, confianza: 0.1), tipo: .sentadilla) == .sinAtleta)
        #expect(EncuadreDelAtleta.evaluar(nil, tipo: .sentadilla) == .sinAtleta)
    }

    @Test func avisaSiQuedaAlBorde() {
        let pegado = fotograma(ladoIzquierdo, en: CGPoint(x: 0.01, y: 0.5))
        #expect(EncuadreDelAtleta.evaluar(pegado, tipo: .sentadilla) == .muyAlBorde)
    }

    @Test func bancaNoSeEvalua() {
        #expect(EncuadreDelAtleta.evaluar(nil, tipo: .pressBanca) == .noSeEvalua)
    }

    @Test func elAvisoNoParpadea() {
        var estable = EncuadreEstable()
        estable.recibir(.completo)
        estable.recibir(.completo)
        #expect(estable.actual == .sinAtleta)
        estable.recibir(.completo)
        #expect(estable.actual == .completo)
        estable.recibir(.sinAtleta)   // un cuadro suelto no cambia el aviso
        estable.recibir(.completo)
        #expect(estable.actual == .completo)
    }
}
