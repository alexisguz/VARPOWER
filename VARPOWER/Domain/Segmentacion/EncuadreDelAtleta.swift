import CoreGraphics
import Foundation

enum ParteDelCuerpo: CaseIterable, Equatable, Sendable {
    case hombros, muñecas, cadera, rodillas, tobillos

    var nombre: String {
        switch self {
        case .hombros: return "los hombros"
        case .muñecas: return "las muñecas"
        case .cadera: return "la cadera"
        case .rodillas: return "las rodillas"
        case .tobillos: return "los tobillos"
        }
    }

    var articulaciones: [NombreArticulacion] {
        switch self {
        case .hombros: return [.hombroIzquierdo, .hombroDerecho]
        case .muñecas: return [.muñecaIzquierda, .muñecaDerecha]
        case .cadera: return [.caderaIzquierda, .caderaDerecha]
        case .rodillas: return [.rodillaIzquierda, .rodillaDerecha]
        case .tobillos: return [.tobilloIzquierdo, .tobilloDerecho]
        }
    }
}

enum EncuadreDelAtleta: Equatable, Sendable {
    case sinAtleta
    case faltan([ParteDelCuerpo])
    case muyAlBorde
    case completo
    case noSeEvalua

    static func partesNecesarias(para tipo: TipoLevantamiento) -> [ParteDelCuerpo]? {
        switch tipo {
        case .sentadilla: return [.hombros, .cadera, .rodillas, .tobillos]
        case .pesoMuerto: return [.hombros, .muñecas, .cadera, .rodillas, .tobillos]
        case .pressBanca: return nil
        }
    }

    static func evaluar(_ fotograma: Fotograma?, tipo: TipoLevantamiento,
                        confianzaMinima: Double = 0.3, margen: CGFloat = 0.03) -> EncuadreDelAtleta {
        guard let partes = partesNecesarias(para: tipo) else { return .noSeEvalua }
        guard let fotograma else { return .sinAtleta }
        var faltan: [ParteDelCuerpo] = []
        var alBorde = false
        for parte in partes {
            let visibles = parte.articulaciones.compactMap { nombre -> CGPoint? in
                guard (fotograma.confianzas[nombre] ?? 0) >= confianzaMinima else { return nil }
                return fotograma.puntos[nombre]
            }
            if visibles.isEmpty {
                faltan.append(parte)
            } else if visibles.allSatisfy({ $0.x < margen || $0.x > 1 - margen || $0.y < margen || $0.y > 1 - margen }) {
                alBorde = true
            }
        }
        if faltan.count == partes.count { return .sinAtleta }
        if !faltan.isEmpty { return .faltan(faltan) }
        return alBorde ? .muyAlBorde : .completo
    }

    var mensaje: String {
        switch self {
        case .sinAtleta: return "No se detecta al atleta"
        case .faltan(let partes):
            return "No se ven " + ListFormatter.localizedString(byJoining: partes.map(\.nombre))
        case .muyAlBorde: return "Muy al borde: alejate un poco"
        case .completo: return "Se detecta todo: podés grabar"
        case .noSeEvalua: return "En banca no se comprueba el cuerpo: encuadrá los discos"
        }
    }
}

struct EncuadreEstable: Sendable {
    private(set) var actual: EncuadreDelAtleta = .sinAtleta
    private var candidato: EncuadreDelAtleta?
    private var repeticiones = 0
    var necesarias = 3

    mutating func recibir(_ nuevo: EncuadreDelAtleta) {
        guard nuevo != actual else {
            candidato = nil
            repeticiones = 0
            return
        }
        repeticiones = nuevo == candidato ? repeticiones + 1 : 1
        candidato = nuevo
        guard repeticiones >= necesarias else { return }
        actual = nuevo
        candidato = nil
        repeticiones = 0
    }
}
