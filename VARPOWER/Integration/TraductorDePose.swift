import CoreGraphics
import Foundation
import Vision

/// Un punto del cuerpo tal como lo entrega Vision, sin depender de sus clases (que no se pueden
/// construir a mano en un test).
nonisolated struct PuntoDetectado: Sendable, Equatable {
    /// Coordenadas normalizadas (0...1) con origen ABAJO a la izquierda: el mismo sistema que usa el motor.
    let ubicacion: CGPoint
    /// Confianza de Vision (0...1).
    let confianza: Float
}

/// Todas las articulaciones detectadas en un cuadro del video.
nonisolated struct MuestraDePose: Sendable, Equatable {
    let timestamp: TimeInterval
    let articulaciones: [VNHumanBodyPoseObservation.JointName: PuntoDetectado]
}

/// Resultado de recorrer un video con Vision.
nonisolated struct ExtraccionDePoses: Sendable {
    /// Solo los cuadros donde se detectó a una persona.
    let muestras: [MuestraDePose]
    /// Cuadros que se pasaron por Vision (incluye los que no tenían a nadie).
    let cuadrosAnalizados: Int

    var cuadrosConPersona: Int { muestras.count }

    /// Fracción de los cuadros analizados donde apareció una persona (0...1).
    var proporcionConPersona: Double {
        cuadrosAnalizados == 0 ? 0 : Double(muestras.count) / Double(cuadrosAnalizados)
    }
}

/// Traduce lo que entrega Vision al tipo que entiende el motor de reglas (`Fotograma`).
/// El motor no sabe que Vision existe: toda la traducción vive acá.
enum TraductorDePose {

    /// Articulaciones de Vision que usa el motor, con su nombre en el dominio.
    /// "Left/Right" de Vision es el lado del propio atleta, igual que izquierda/derecha del motor.
    nonisolated static let correspondencias: [(vision: VNHumanBodyPoseObservation.JointName, motor: NombreArticulacion)] = [
        (.leftShoulder, .hombroIzquierdo), (.rightShoulder, .hombroDerecho),
        (.leftElbow, .codoIzquierdo), (.rightElbow, .codoDerecho),
        (.leftWrist, .muñecaIzquierda), (.rightWrist, .muñecaDerecha),
        (.leftHip, .caderaIzquierda), (.rightHip, .caderaDerecha),
        (.leftKnee, .rodillaIzquierda), (.rightKnee, .rodillaDerecha),
        (.leftAnkle, .tobilloIzquierdo), (.rightAnkle, .tobilloDerecho)
    ]

    /// Convierte una muestra en un `Fotograma`, descartando los puntos con confianza baja
    /// (Vision devuelve confianza 0 y una posición sin sentido para lo que no pudo ubicar).
    /// nil si no queda ninguna articulación.
    static func fotograma(de muestra: MuestraDePose, confianzaMinima: Float = 0.3) -> Fotograma? {
        var puntos: [NombreArticulacion: CGPoint] = [:]
        var confianzas: [NombreArticulacion: Double] = [:]

        for (nombreVision, nombreMotor) in correspondencias {
            guard let punto = muestra.articulaciones[nombreVision], punto.confianza >= confianzaMinima else { continue }
            puntos[nombreMotor] = punto.ubicacion
            confianzas[nombreMotor] = Double(punto.confianza)
        }
        guard !puntos.isEmpty else { return nil }
        return Fotograma(timestamp: muestra.timestamp, puntos: puntos, confianzas: confianzas)
    }

    /// Secuencia completa para el motor, ordenada por tiempo.
    static func fotogramas(de extraccion: ExtraccionDePoses, confianzaMinima: Float = 0.3) -> [Fotograma] {
        extraccion.muestras
            .compactMap { fotograma(de: $0, confianzaMinima: confianzaMinima) }
            .sorted { $0.timestamp < $1.timestamp }
    }
}
