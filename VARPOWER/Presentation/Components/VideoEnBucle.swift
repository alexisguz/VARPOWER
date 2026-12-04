import AVFoundation
import SwiftUI

/// Un video que se repite sin parar, sin sonido y sin controles, llenando el espacio (recorta lo que sobra).
/// Es decorativo: VoiceOver lo ignora.
struct VideoEnBucle: UIViewRepresentable {
    let url: URL
    var pausado = false

    func makeUIView(context: Context) -> VistaDeReproductor {
        VistaDeReproductor(url: url)
    }

    func updateUIView(_ vista: VistaDeReproductor, context: Context) {
        if pausado { vista.reproductor.pause() } else { vista.reproductor.play() }
    }
}

final class VistaDeReproductor: UIView {
    let reproductor = AVQueuePlayer()
    private var bucle: AVPlayerLooper?

    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var capa: AVPlayerLayer { layer as! AVPlayerLayer }

    init(url: URL) {
        super.init(frame: .zero)
        reproductor.isMuted = true
        reproductor.preventsDisplaySleepDuringVideoPlayback = false
        bucle = AVPlayerLooper(player: reproductor, templateItem: AVPlayerItem(url: url))
        capa.player = reproductor
        capa.videoGravity = .resizeAspectFill
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { nil }
}
