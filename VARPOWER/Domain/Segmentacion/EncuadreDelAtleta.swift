import CoreGraphics
import Foundation

/// Una parte del cuerpo que el análisis necesita ver.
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

/// Dice, antes de grabar, si lo que se ve alcanza para analizar el levantamiento.
enum EncuadreDelAtleta: Equatable, Sendable {
    case sinAtleta
    case faltan([ParteDelCuerpo])
    /// Se ve todo, pero alguna parte está pegada al borde: con el movimiento se va a salir.
    case muyAlBorde
    case completo
    /// El levantamiento no se analiza con la pose del cuerpo (press de banca).
    case noSeEvalua

    /// Lo que el motor de reglas necesita en cada levantamiento. nil = no usa la pose.
    static func partesNecesarias(para tipo: TipoLevantamiento) -> [ParteDelCuerpo]? {
        switch tipo {
        case .sentadilla: return [.hombros, .cadera, .rodillas, .tobillos]
        case .pesoMuerto: return [.hombros, .muñecas, .cadera, .rodillas, .tobillos]
        case .pressBanca: return nil
        }
    }

    /// De costado un lado del cuerpo tapa al otro: alcanza con ver UNO de los dos.
    /// - Parameter margen: fracción del cuadro, desde cada borde, que se considera "al borde".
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

/// Evita que el aviso parpadee: un estado nuevo se muestra recién cuando se repite varias veces seguidas.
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
