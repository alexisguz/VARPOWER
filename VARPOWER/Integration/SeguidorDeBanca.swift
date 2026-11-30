import AVFoundation
import CoreGraphics
import Foundation
import Vision

/// Lo que el atleta marca sobre un cuadro del video, antes de que la barra empiece a bajar.
/// Los recuadros están en coordenadas normalizadas con el origen ABAJO a la izquierda (como Vision),
/// sobre la imagen ya derecha (tal como se ve).
nonisolated struct MarcasDeBanca: Codable, Equatable, Sendable {
    /// Segundo del video sobre el que se marcó: desde ahí se empieza a seguir.
    var tiempo: TimeInterval
    /// Tiene que encerrar justo el disco: su altura se usa como medida de referencia.
    var discoCercano: CGRect
    /// La parte visible del disco del otro lado. nil si no se ve.
    var discoLejano: CGRect?
    /// El borde del short a la altura de la cadera. nil si no se ve.
    var cadera: CGRect?
}

enum ErrorDeSeguimiento: LocalizedError, Equatable {
    case noSePudoLeer
    case visionNoDisponible(String)

    var errorDescription: String? {
        switch self {
        case .noSePudoLeer:
            return "No se pudo leer el video."
        case .visionNoDisponible(let detalle):
            #if targetEnvironment(simulator)
            return "El seguimiento de Vision puede no funcionar en el simulador de iOS. Probá en un iPhone real. (\(detalle))"
            #else
            return "No se pudo seguir lo que marcaste: \(detalle)"
            #endif
        }
    }
}

/// Sigue en el video lo que el atleta marcó. Es un protocolo para poder reemplazarlo en los tests.
nonisolated protocol SeguidorDeBanca {
    /// - Parameter hasta: Segundo del video donde termina el seguimiento (el final del recorte); nil = hasta el final.
    func seguir(en url: URL, marcas: MarcasDeBanca, hasta: TimeInterval?, fpsMaximo: Double) async throws -> SeguimientoDeBanca
}

/// Implementación real con `VNTrackObjectRequest`: no necesita entrenar ningún modelo y corre en el dispositivo.
///
/// Cada objeto se sigue por separado, cuadro a cuadro, desde el cuadro marcado hasta el final del video. Si Vision
/// pierde uno, ese deja de tener posiciones (las reglas que lo necesitan quedan "no evaluables") y los demás siguen.
/// Ojo: Vision puede quedarse pegado a otra cosa sin avisar; por eso el visor dibuja los recuadros sobre el video.
nonisolated struct SeguidorVision: SeguidorDeBanca {

    private struct Objeto {
        let manejador = VNSequenceRequestHandler()
        var observacion: VNDetectedObjectObservation
        var posiciones: [PosicionSeguida]
        var perdido = false
    }

    @concurrent
    func seguir(en url: URL, marcas: MarcasDeBanca, hasta: TimeInterval?, fpsMaximo: Double) async throws -> SeguimientoDeBanca {
        let asset = AVURLAsset(url: url)
        guard let pista = try await asset.loadTracks(withMediaType: .video).first else { throw ErrorDeSeguimiento.noSePudoLeer }
        let duracion = try await asset.load(.duration).seconds
        let fpsDelVideo = Double(try await pista.load(.nominalFrameRate))
        let fps = min(fpsMaximo, fpsDelVideo > 0 ? fpsDelVideo : fpsMaximo)
        let fin = min(hasta ?? duracion, duracion)
        guard duracion.isFinite, fps > 0, marcas.tiempo < fin else { throw ErrorDeSeguimiento.noSePudoLeer }

        let generador = AVAssetImageGenerator(asset: asset)
        generador.appliesPreferredTrackTransform = true   // imágenes derechas, como las ve el atleta al marcar
        generador.requestedTimeToleranceBefore = .zero
        generador.requestedTimeToleranceAfter = .zero
        let cuadros = max(Int((fin - marcas.tiempo) * fps), 1)
        let tiempos = (0..<cuadros).map { CMTime(seconds: marcas.tiempo + Double($0) / fps, preferredTimescale: 600) }

        let cajas = [marcas.discoCercano, marcas.discoLejano, marcas.cadera]
        var objetos: [Objeto?] = cajas.map { _ in nil }
        var alturaDelDisco = 0.0
        var ultimoTiempo = -Double.infinity
        var leidos = 0

        for await resultado in generador.images(for: tiempos) {
            try Task.checkCancellation()
            guard case .success(_, let imagen, let instante) = resultado else { continue }
            let tiempo = instante.seconds
            guard tiempo > ultimoTiempo else { continue }
            ultimoTiempo = tiempo
            leidos += 1

            if leidos == 1 {
                alturaDelDisco = marcas.discoCercano.height
                objetos = cajas.map { caja in
                    caja.map { Objeto(observacion: VNDetectedObjectObservation(boundingBox: $0), posiciones: [Self.posicion(tiempo, $0, confianza: 1)]) }
                }
                continue
            }

            for i in objetos.indices {
                guard var objeto = objetos[i], !objeto.perdido else { continue }
                let pedido = VNTrackObjectRequest(detectedObjectObservation: objeto.observacion)
                pedido.trackingLevel = .accurate
                do {
                    try objeto.manejador.perform([pedido], on: imagen)
                } catch {
                    // Si falla ya en el primer cuadro, el seguimiento no funciona en este equipo.
                    if leidos == 2 { throw ErrorDeSeguimiento.visionNoDisponible(error.localizedDescription) }
                    objeto.perdido = true
                }
                if !objeto.perdido, let nueva = pedido.results?.first as? VNDetectedObjectObservation {
                    objeto.observacion = nueva
                    objeto.posiciones.append(Self.posicion(tiempo, nueva.boundingBox, confianza: Double(nueva.confidence)))
                } else {
                    objeto.perdido = true
                }
                objetos[i] = objeto
            }
        }

        guard leidos > 1, let cercano = objetos[0] else { throw ErrorDeSeguimiento.noSePudoLeer }
        return SeguimientoDeBanca(
            diametroDelDisco: alturaDelDisco,
            discoCercano: cercano.posiciones,
            discoLejano: objetos[1]?.posiciones ?? [],
            cadera: objetos[2]?.posiciones ?? []
        )
    }

    private static func posicion(_ tiempo: TimeInterval, _ caja: CGRect, confianza: Double) -> PosicionSeguida {
        PosicionSeguida(tiempo: tiempo, centroX: caja.midX, centroY: caja.midY, ancho: caja.width, alto: caja.height, confianza: confianza)
    }
}
