import CoreGraphics
import Foundation
import Vision

struct HuesoDelEsqueleto: Equatable {
    let desde: CGPoint
    let hasta: CGPoint
    let confianza: Float
}

struct PuntoDelEsqueleto: Equatable {
    let ubicacion: CGPoint
    let confianza: Float
}

enum Esqueleto {

    static let conexiones: [(VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName)] = [
        (.leftShoulder, .rightShoulder), (.leftHip, .rightHip),
        (.leftShoulder, .leftHip), (.rightShoulder, .rightHip),
        (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle)
    ]

    static func huesos(de muestra: MuestraDePose, confianzaMinima: Float = 0.1) -> [HuesoDelEsqueleto] {
        conexiones.compactMap { origen, destino in
            guard let a = muestra.articulaciones[origen], let b = muestra.articulaciones[destino],
                  a.confianza >= confianzaMinima, b.confianza >= confianzaMinima else { return nil }
            return HuesoDelEsqueleto(desde: a.ubicacion, hasta: b.ubicacion, confianza: min(a.confianza, b.confianza))
        }
    }

    static func puntos(de muestra: MuestraDePose, confianzaMinima: Float = 0.1) -> [PuntoDelEsqueleto] {
        TraductorDePose.correspondencias.compactMap { nombre, _ in
            guard let punto = muestra.articulaciones[nombre], punto.confianza >= confianzaMinima else { return nil }
            return PuntoDelEsqueleto(ubicacion: punto.ubicacion, confianza: punto.confianza)
        }
    }

    static func punto(_ normalizado: CGPoint, en rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + normalizado.x * rect.width, y: rect.minY + (1 - normalizado.y) * rect.height)
    }

    static func rectaDelVideo(tamaño: CGSize, en contenedor: CGRect) -> CGRect {
        guard tamaño.width > 0, tamaño.height > 0, contenedor.width > 0, contenedor.height > 0 else { return contenedor }
        let escala = min(contenedor.width / tamaño.width, contenedor.height / tamaño.height)
        let ancho = tamaño.width * escala
        let alto = tamaño.height * escala
        return CGRect(x: contenedor.midX - ancho / 2, y: contenedor.midY - alto / 2, width: ancho, height: alto)
    }
}
