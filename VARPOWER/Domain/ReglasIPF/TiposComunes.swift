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
    /// `diferenciaAltura`: mayor desplazamiento de la cadera respecto a su posición
    /// inicial, como fracción de la escala corporal. Se considera violación si supera 0.10.
    case gluteosDespegados(diferenciaAltura: Double)
    /// `tiempoReal`: mayor tiempo continuo (en segundos) que la barra estuvo quieta
    /// tocando el pecho. Es menor que la duración mínima exigida.
    case sinPausaEnPecho(tiempoReal: Double)
    case bloqueoIncompleto(anguloDetectado: Double)
    /// `velocidadPico`: mayor velocidad de la barra en el tramo final, en escalas
    /// corporales por segundo. Se considera pérdida de control si supera 3.0.
    case perdidaDeControl(velocidadPico: Double)
}

struct ResultadoValidacion {
    let esValido: Bool
    let violaciones: [ViolacionRegla]
    /// Evidencia visual (fotogramas clave) para HU-005/HU-006.
    /// Todavía sin completar: queda pendiente definir qué frame mostrar por cada violación.
    let fotogramasDestacados: [Fotograma]
}
