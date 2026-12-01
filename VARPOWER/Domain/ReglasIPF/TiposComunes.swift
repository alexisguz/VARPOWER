import Foundation
import CoreGraphics

/// Nombres de las articulaciones que el motor de reglas espera recibir por
/// cada Fotograma. NO es el tipo de Vision (VNHumanBodyPoseObservation.JointName):
/// es un tipo propio, para que este módulo no dependa de Vision ni sepa que existe.
/// La traducción desde Vision se hace en la capa de integración (paso 3 del roadmap,
/// todavía no construida), fuera de este módulo.
enum NombreArticulacion: Hashable, CaseIterable {
    case hombroIzquierdo, hombroDerecho
    case codoIzquierdo, codoDerecho
    case muñecaIzquierda, muñecaDerecha
    case caderaIzquierda, caderaDerecha
    case rodillaIzquierda, rodillaDerecha
    case tobilloIzquierdo, tobilloDerecho
}

/// Lo que se detectó del atleta en un instante puntual del video.
struct Fotograma {
    let timestamp: TimeInterval
    let puntos: [NombreArticulacion: CGPoint]
    let confianzas: [NombreArticulacion: Double]
}

/// Una muestra de un punto derivado (ej. la posición de la barra) en un
/// instante, usada por las funciones de análisis temporal en Geometria.swift.
struct MuestraTemporal {
    let timestamp: TimeInterval
    let punto: CGPoint?
}

enum TipoLevantamiento: String {
    case sentadilla
    case pressBanca
    case pesoMuerto
}

/// Motivos por los que un intento puede ser inválido.
///
/// Las medidas distancia/velocidad están NORMALIZADAS por la escala corporal del
/// atleta (distancia hombro-cadera, ver `escalaCorporal`), así no dependen de qué
/// tan cerca está la cámara. 0.10 significa "10% de la distancia hombro-cadera".
enum ViolacionRegla: Equatable {
    case datosInsuficientes
    /// `deficit`: cuánto le faltó a la cadera para pasar por debajo de la rodilla en
    /// su punto más bajo, como fracción de la escala corporal (0.10 = faltó 10%).
    /// Siempre >= 0; si ambos lados fueron medibles se informa el más cercano a cumplir.
    case profundidadInsuficiente(deficit: Double)
    case reboteEnFondo
    /// Press de banca. `diferenciaAltura`: cuánto subió la cadera respecto de su posición en el bloqueo inicial,
    /// como fracción del diámetro del disco marcado.
    case gluteosDespegados(diferenciaAltura: Double)
    /// `tiempoReal`: mayor tiempo continuo (en segundos) que la barra estuvo quieta
    /// tocando el pecho. Es menor que la duración mínima exigida.
    case sinPausaEnPecho(tiempoReal: Double)
    /// Press de banca: la barra bajó mientras se empujaba. Alcanza con que baje UN lado (criterio de la app, más
    /// estricto que el texto IPF, que habla de toda la barra). `caida`: cuánto bajó, como fracción del recorrido de
    /// ese lado. `ladoLejano`: si el lado que más bajó es el del disco más alejado de la cámara.
    case descensoEnLaSubida(caida: Double, ladoLejano: Bool)
    case bloqueoIncompleto(anguloDetectado: Double)
    /// El atleta soltó la barra de las manos antes de devolverla a la plataforma.
    /// `alturaSobreLaCadera`: cuánto llegaron a estar las muñecas POR ENCIMA de la cadera, en escalas corporales.
    /// Con la barra agarrada eso es imposible (ver `detectarSueltaDeBarra`).
    case barraSoltada(alturaSobreLaCadera: Double)
}

extension ViolacionRegla {
    /// La regla que esta falta incumple. nil para `datosInsuficientes`, que no es una falta.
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

/// Situaciones que la app no puede juzgar sola: no anulan el intento, pero piden que una persona lo revise.
enum AdvertenciaRegla: Equatable {
    /// Peso muerto: al final del tramo las muñecas no volvieron a la altura que tenían con la barra en la plataforma.
    /// `diferencia`: cuánto quedaron por encima, en escalas corporales. Puede ser que la barra se haya soltado
    /// antes de llegar al piso, o que Vision haya medido mal las muñecas.
    case barraNoVolvioALaPlataforma(diferencia: Double)
}

/// Cada una de las reglas que la app sabe evaluar.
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
    /// No se pudo medir (por ejemplo, desde ese ángulo no se ve lo necesario). No se inventa un resultado.
    case noEvaluable
}

struct EvaluacionDeRegla: Equatable {
    let regla: ReglaIPF
    let estado: EstadoDeRegla

    init(_ regla: ReglaIPF, _ estado: EstadoDeRegla) {
        self.regla = regla
        self.estado = estado
    }

    /// Traduce lo que devuelve una función `verificar...`: nil = cumple y `.datosInsuficientes` = no evaluable.
    init(_ regla: ReglaIPF, verificacion: ViolacionRegla?) {
        switch verificacion {
        case nil: self.init(regla, .cumple)
        case .datosInsuficientes?: self.init(regla, .noEvaluable)
        case let violacion?: self.init(regla, .noCumple(violacion))
        }
    }
}

enum Veredicto: Equatable {
    /// Todas las reglas se pudieron medir y se cumplen.
    case valido
    /// Al menos una regla no se cumple (aunque otras no se hayan podido medir).
    case nulo
    /// No se detectó ninguna falta, pero quedó algo sin medir: NO se declara válido.
    case incompleto
}

struct ResultadoValidacion {
    /// El resultado de cada regla del levantamiento.
    let reglas: [EvaluacionDeRegla]
    /// No cambian el veredicto: marcan lo que conviene mirar en el video.
    var advertencias: [AdvertenciaRegla] = []
    /// Evidencia visual (fotogramas clave) para HU-005/HU-006.
    /// Todavía sin completar: queda pendiente definir qué frame mostrar por cada violación.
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

    /// No se pudo medir ninguna regla: el análisis no dice nada.
    var nadaSePudoMedir: Bool { reglas.allSatisfy { $0.estado == .noEvaluable } }
}
