import AVFoundation

nonisolated enum AudioDeLaApp {
    static func paraReproducir() {
        let sesion = AVAudioSession.sharedInstance()
        try? sesion.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
        try? sesion.setActive(true)
    }

    static func paraGrabar() {
        let sesion = AVAudioSession.sharedInstance()
        try? sesion.setCategory(.playAndRecord, mode: .videoRecording, options: [.mixWithOthers, .defaultToSpeaker])
        try? sesion.setActive(true)
    }
}
