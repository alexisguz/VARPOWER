import Foundation
import CoreGraphics

enum NombreArticulacion: Hashable, CaseIterable {
    case hombroIzquierdo, hombroDerecho
    case codoIzquierdo, codoDerecho
    case muñecaIzquierda, muñecaDerecha
    case caderaIzquierda, caderaDerecha
    case rodillaIzquierda, rodillaDerecha
    case tobilloIzquierdo, tobilloDerecho
}

struct Fotograma {
    let timestamp: TimeInterval
    let puntos: [NombreArticulacion: CGPoint]
    let confianzas: [NombreArticulacion: Double]
}

struct MuestraTemporal {
    let timestamp: TimeInterval
    let punto: CGPoint?
}

enum TipoLevantamiento: String {
    case sentadilla
    case pressBanca
    case pesoMuerto
}

enum ViolacionRegla: Equatable {
    case datosInsuficientes
    case profundidadInsuficiente(deficit: Double)
    case reboteEnFondo
    case gluteosDespegados(diferenciaAltura: Double)
    case sinPausaEnPecho(tiempoReal: Double)
    case descensoEnLaSubida(caida: Double, ladoLejano: Bool)
    case bloqueoIncompleto(anguloDetectado: Double)
    case barraSoltada(alturaSobreLaCadera: Double)
}

extension ViolacionRegla {
    var regla: ReglaIPF? {
        switch self {
        case .datosInsuficientes: return nil
        case .profundidadInsuficiente: return .profundidad
        case .reboteEnFondo: return .rebote
        case .gluteosDespegados: return .gluteosEnBanco
        case .sinPausaEnPecho: return .pausaEnPecho
        case .descensoEnLaSubida: return .descensoEnLaSubida
        case .bloqueoIncompleto: return .bloqueoDeRodillas
        case .barraSoltada: return .controlDeLaBarra
        }
    }
}

enum AdvertenciaRegla: Equatable {
    case barraNoVolvioALaPlataforma(diferencia: Double)
}

enum ReglaIPF: String, CaseIterable {
    case profundidad
    case rebote
    case bloqueoDeRodillas
    case controlDeLaBarra
    case pausaEnPecho
    case descensoEnLaSubida
    case gluteosEnBanco
}

enum EstadoDeRegla: Equatable {
    case cumple
    case noCumple(ViolacionRegla)
    case noEvaluable
}

struct EvaluacionDeRegla: Equatable {
    let regla: ReglaIPF
    let estado: EstadoDeRegla

    init(_ regla: ReglaIPF, _ estado: EstadoDeRegla) {
        self.regla = regla
        self.estado = estado
    }

    init(_ regla: ReglaIPF, verificacion: ViolacionRegla?) {
        switch verificacion {
        case nil: self.init(regla, .cumple)
        case .datosInsuficientes?: self.init(regla, .noEvaluable)
        case let violacion?: self.init(regla, .noCumple(violacion))
        }
    }
}

enum Veredicto: Equatable {
    case valido
    case nulo
    case incompleto
}

struct ResultadoValidacion {
    let reglas: [EvaluacionDeRegla]
    var advertencias: [AdvertenciaRegla] = []
    var fotogramasDestacados: [Fotograma] = []

    var violaciones: [ViolacionRegla] {
        reglas.compactMap { if case .noCumple(let violacion) = $0.estado { return violacion } else { return nil } }
    }

    var reglasNoEvaluables: [ReglaIPF] { reglas.filter { $0.estado == .noEvaluable }.map(\.regla) }

    var reglasCumplidas: [ReglaIPF] { reglas.filter { $0.estado == .cumple }.map(\.regla) }

    var veredicto: Veredicto {
        if !violaciones.isEmpty { return .nulo }
        return reglas.isEmpty || !reglasNoEvaluables.isEmpty ? .incompleto : .valido
    }

    var esValido: Bool { veredicto == .valido }

    var nadaSePudoMedir: Bool { reglas.allSatisfy { $0.estado == .noEvaluable } }
}
