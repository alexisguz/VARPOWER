import CoreGraphics
import Foundation
import Vision

/// Un hueso del esqueleto, en coordenadas normalizadas de Vision.
struct HuesoDelEsqueleto: Equatable {
    let desde: CGPoint
    let hasta: CGPoint
    /// La menor de las confianzas de sus dos extremos.
    let confianza: Float
}

struct PuntoDelEsqueleto: Equatable {
    let ubicacion: CGPoint
    let confianza: Float
}

/// Geometría del esqueleto que se dibuja sobre el video.
enum Esqueleto {

    /// Pares de articulaciones que se unen con una línea.
    static let conexiones: [(VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName)] = [
        (.leftShoulder, .rightShoulder), (.leftHip, .rightHip),                      // hombros y cadera
        (.leftShoulder, .leftHip), (.rightShoulder, .rightHip),                      // torso
        (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),                       // brazo izquierdo
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),                   // brazo derecho
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),                              // pierna izquierda
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle)                           // pierna derecha
    ]

    /// Huesos que se pueden dibujar: los dos extremos tienen que haberse detectado con al menos `confianzaMinima`.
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

    /// Pasa un punto normalizado de Vision (origen ABAJO a la izquierda, Y hacia arriba) a coordenadas de
    /// pantalla (origen ARRIBA a la izquierda) dentro del rectángulo donde se ve el video.
    static func punto(_ normalizado: CGPoint, en rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + normalizado.x * rect.width, y: rect.minY + (1 - normalizado.y) * rect.height)
    }

    /// Rectángulo que ocupa el video dentro de su contenedor, manteniendo la proporción (barras negras a los lados o arriba y abajo).
    static func rectaDelVideo(tamaño: CGSize, en contenedor: CGRect) -> CGRect {
        guard tamaño.width > 0, tamaño.height > 0, contenedor.width > 0, contenedor.height > 0 else { return contenedor }
        let escala = min(contenedor.width / tamaño.width, contenedor.height / tamaño.height)
        let ancho = tamaño.width * escala
        let alto = tamaño.height * escala
        return CGRect(x: contenedor.midX - ancho / 2, y: contenedor.midY - alto / 2, width: ancho, height: alto)
    }
}
