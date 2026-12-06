import AVFoundation

/// Configura el audio de la app para que conviva con la música que el atleta está escuchando
/// (Spotify, Apple Music, etc.) en vez de cortarla.
nonisolated enum AudioDeLaApp {
    /// Para reproducir videos: el sonido se mezcla con lo que ya suena.
    static func paraReproducir() {
        let sesion = AVAudioSession.sharedInstance()
        try? sesion.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
        try? sesion.setActive(true)
    }

    /// Para grabar con micrófono: la música sigue sonando mientras se graba.
    static func paraGrabar() {
        let sesion = AVAudioSession.sharedInstance()
        try? sesion.setCategory(.playAndRecord, mode: .videoRecording, options: [.mixWithOthers, .defaultToSpeaker])
        try? sesion.setActive(true)
    }
}
