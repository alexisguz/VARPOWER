import AVFoundation
import SwiftUI

/// Vista de UIKit cuya capa es la del reproductor (SwiftUI no ofrece un reproductor sin controles propios).
private final class VistaDeVideo: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var capa: AVPlayerLayer { layer as! AVPlayerLayer }
}

private struct CapaDeVideo: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> VistaDeVideo {
        let vista = VistaDeVideo()
        vista.backgroundColor = .black
        vista.capa.videoGravity = .resizeAspect
        vista.capa.player = player
        return vista
    }

    func updateUIView(_ vista: VistaDeVideo, context: Context) {
        vista.capa.player = player
    }
}

/// El video con el esqueleto detectado por Vision dibujado encima, cuadro a cuadro.
struct VideoConEsqueleto: View {
    let reproductor: ReproductorDeAnalisis
    let modelo: ModeloDeAnalisisVisual

    var body: some View {
        // Se leen acá (y no dentro del Canvas) para que SwiftUI redibuje en cada cambio de instante.
        let tiempo = reproductor.tiempo
        let tamañoDelVideo = reproductor.tamañoDelVideo
        let muestra = modelo.muestra(cercaDe: tiempo)
        let enElTramo = modelo.estaEnElTramo(tiempo)

        ZStack {
            CapaDeVideo(player: reproductor.player)
            Canvas { contexto, tamaño in
                guard let muestra else { return }
                let recta = Esqueleto.rectaDelVideo(tamaño: tamañoDelVideo, en: CGRect(origin: .zero, size: tamaño))
                // Dentro del tramo analizado el esqueleto va en verde; fuera de él, en gris.
                let color: Color = enElTramo ? Color(red: 0.25, green: 0.85, blue: 0.55) : Color(white: 0.8)

                for hueso in Esqueleto.huesos(de: muestra) {
                    var camino = Path()
                    camino.move(to: Esqueleto.punto(hueso.desde, en: recta))
                    camino.addLine(to: Esqueleto.punto(hueso.hasta, en: recta))
                    // Cuanto menos confianza, más transparente.
                    contexto.stroke(camino, with: .color(color.opacity(0.35 + 0.65 * Double(hueso.confianza))), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                }
                for punto in Esqueleto.puntos(de: muestra) {
                    let centro = Esqueleto.punto(punto.ubicacion, en: recta)
                    let radio: CGFloat = 5
                    let relleno: Color = punto.confianza < 0.5 ? .orange : .white   // naranja = Vision no está segura
                    contexto.fill(Path(ellipseIn: CGRect(x: centro.x - radio, y: centro.y - radio, width: radio * 2, height: radio * 2)), with: .color(relleno))
                }
            }
            .allowsHitTesting(false)
        }
    }
}
