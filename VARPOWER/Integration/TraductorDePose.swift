import CoreGraphics
import Foundation
import Vision

nonisolated struct PuntoDetectado: Sendable, Equatable {
    let ubicacion: CGPoint
    let confianza: Float
}

nonisolated struct MuestraDePose: Sendable, Equatable {
    let timestamp: TimeInterval
    let articulaciones: [VNHumanBodyPoseObservation.JointName: PuntoDetectado]
}

nonisolated struct ExtraccionDePoses: Sendable {
    let muestras: [MuestraDePose]
    let cuadrosAnalizados: Int

    var cuadrosConPersona: Int { muestras.count }

    var proporcionConPersona: Double {
        cuadrosAnalizados == 0 ? 0 : Double(muestras.count) / Double(cuadrosAnalizados)
    }
}

enum TraductorDePose {

    nonisolated static let correspondencias: [(vision: VNHumanBodyPoseObservation.JointName, motor: NombreArticulacion)] = [
        (.leftShoulder, .hombroIzquierdo), (.rightShoulder, .hombroDerecho),
        (.leftElbow, .codoIzquierdo), (.rightElbow, .codoDerecho),
        (.leftWrist, .muñecaIzquierda), (.rightWrist, .muñecaDerecha),
        (.leftHip, .caderaIzquierda), (.rightHip, .caderaDerecha),
        (.leftKnee, .rodillaIzquierda), (.rightKnee, .rodillaDerecha),
        (.leftAnkle, .tobilloIzquierdo), (.rightAnkle, .tobilloDerecho)
    ]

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

    static func fotogramas(de extraccion: ExtraccionDePoses, confianzaMinima: Float = 0.3) -> [Fotograma] {
        extraccion.muestras
            .compactMap { fotograma(de: $0, confianzaMinima: confianzaMinima) }
            .sorted { $0.timestamp < $1.timestamp }
    }
}
