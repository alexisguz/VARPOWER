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
enum ViolacionRegla: Equatable {
    case datosInsuficientes
    case profundidadInsuficiente(anguloDetectado: Double)
    case reboteEnFondo
    case gluteosDespegados
    case sinPausaEnPecho
    case bloqueoIncompleto(anguloDetectado: Double)
    case perdidaDeControl
}

struct ResultadoValidacion {
    let esValido: Bool
    let violaciones: [ViolacionRegla]
    /// Evidencia visual (fotogramas clave) para HU-005/HU-006.
    /// Todavía sin completar: queda pendiente definir qué frame mostrar por cada violación.
    let fotogramasDestacados: [Fotograma]
}
