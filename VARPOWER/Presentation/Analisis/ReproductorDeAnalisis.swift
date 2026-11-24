import AVFoundation
import Foundation
import Observation

/// Reproduce el video de un análisis y avisa en qué instante está, para sincronizar el esqueleto y el gráfico.
@Observable
final class ReproductorDeAnalisis {
    let player: AVPlayer

    /// Instante actual, en segundos.
    private(set) var tiempo: TimeInterval = 0
    private(set) var duracion: TimeInterval = 0
    private(set) var estaReproduciendo = false
    /// Tamaño del video YA girado (un video vertical de iPhone se guarda "acostado" con una transformación).
    private(set) var tamañoDelVideo: CGSize = .zero
    private(set) var velocidad: Float = 1

    @ObservationIgnored private var observadorDeTiempo: Any?
    @ObservationIgnored private var observadorDeFin: NSObjectProtocol?

    init(url: URL) {
        player = AVPlayer(playerItem: AVPlayerItem(url: url))
        player.actionAtItemEnd = .pause

        // 60 avisos por segundo alcanzan para que el esqueleto siga cada cuadro de un video de 30 fps.
        observadorDeTiempo = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 60), queue: .main) { [weak self] instante in
            MainActor.assumeIsolated { self?.tiempo = instante.seconds }
        }
        observadorDeFin = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.estaReproduciendo = false }
        }
        Task { await cargarPropiedades(url: url) }
    }

    private func cargarPropiedades(url: URL) async {
        let asset = AVURLAsset(url: url)
        if let segundos = try? await asset.load(.duration).seconds, segundos.isFinite { duracion = segundos }
        if let pista = try? await asset.loadTracks(withMediaType: .video).first,
           let tamaño = try? await pista.load(.naturalSize),
           let transformacion = try? await pista.load(.preferredTransform) {
            let girado = tamaño.applying(transformacion)
            tamañoDelVideo = CGSize(width: abs(girado.width), height: abs(girado.height))
        }
    }

    /// Hay que llamarlo al cerrar la pantalla: quita los observadores y detiene el video.
    func detener() {
        player.pause()
        estaReproduciendo = false
        if let observadorDeTiempo { player.removeTimeObserver(observadorDeTiempo) }
        observadorDeTiempo = nil
        if let observadorDeFin { NotificationCenter.default.removeObserver(observadorDeFin) }
        observadorDeFin = nil
    }

    func reproducirOPausar() {
        if estaReproduciendo {
            player.pause()
            estaReproduciendo = false
        } else {
            // Si estaba al final, arranca de nuevo.
            if duracion > 0, tiempo >= duracion - 0.05 { ir(a: 0) }
            player.rate = velocidad
            estaReproduciendo = true
        }
    }

    func ir(a nuevoTiempo: TimeInterval) {
        let destino = min(max(nuevoTiempo, 0), duracion > 0 ? duracion : nuevoTiempo)
        tiempo = destino
        player.seek(to: CMTime(seconds: destino, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// Avanza o retrocede cuadros (pausa el video primero).
    func avanzarCuadros(_ cuadros: Int) {
        if estaReproduciendo { reproducirOPausar() }
        player.currentItem?.step(byCount: cuadros)
        tiempo = player.currentTime().seconds
    }

    func cambiarVelocidad(_ nueva: Float) {
        velocidad = nueva
        if estaReproduciendo { player.rate = nueva }
    }
}
