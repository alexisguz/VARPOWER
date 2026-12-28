import ARKit
import AVFoundation
import Vision

nonisolated final class CamaraGuiada: NSObject, ARSessionDelegate, @unchecked Sendable {
    let sesion = ARSession()
    private let cola = DispatchQueue(label: "varpower.guiada")
    private let colaDeVision = DispatchQueue(label: "varpower.guiada.vision")

    private var escritor: AVAssetWriter?
    private var entradaDeVideo: AVAssetWriterInput?
    private var entradaDeAudio: AVAssetWriterInput?
    private var adaptador: AVAssetWriterInputPixelBufferAdaptor?
    private var grabando = false
    private var empezoAEscribir = false
    private var visionOcupada = false
    private var ultimaLectura: TimeInterval = 0

    var alDetectar: (@Sendable (MuestraDePose?) -> Void)?
    var alMoverse: (@Sendable (SIMD3<Float>) -> Void)?

    private static let intervaloDeVision: TimeInterval = 0.1

    static var disponible: Bool { ARWorldTrackingConfiguration.isSupported }

    static var formato: ARConfiguration.VideoFormat? {
        let formatos = ARWorldTrackingConfiguration.supportedVideoFormats
        let candidatos = formatos.filter {
            $0.imageResolution.width <= 1920 && $0.imageResolution.width * 9 == $0.imageResolution.height * 16
        }
        return candidatos.max { a, b in
            (a.framesPerSecond, a.imageResolution.height) < (b.framesPerSecond, b.imageResolution.height)
        } ?? formatos.first
    }

    func iniciar(conAudio: Bool) {
        if conAudio { AudioDeLaApp.paraGrabar() }
        let configuracion = ARWorldTrackingConfiguration()
        configuracion.planeDetection = [.horizontal]
        if let formato = Self.formato { configuracion.videoFormat = formato }
        configuracion.providesAudioData = conAudio
        sesion.delegateQueue = cola
        sesion.delegate = self
        sesion.run(configuracion, options: [.resetTracking, .removeExistingAnchors])
    }

    func detener() {
        sesion.pause()
        cola.async {
            self.grabando = false
            if let escritor = self.escritor {
                escritor.cancelWriting()
                self.limpiar()
            }
            AudioDeLaApp.paraReproducir()
        }
    }

    func empezarAGrabar() {
        cola.async { self.grabando = true }
    }

    func detenerGrabacion() async throws -> URL {
        try await withCheckedThrowingContinuation { continuacion in
            cola.async {
                self.grabando = false
                guard let escritor = self.escritor, self.empezoAEscribir else {
                    self.escritor?.cancelWriting()
                    self.limpiar()
                    continuacion.resume(throwing: ErrorDeCaptura.noSeGuardo)
                    return
                }
                self.entradaDeVideo?.markAsFinished()
                self.entradaDeAudio?.markAsFinished()
                let url = escritor.outputURL
                self.limpiar()
                escritor.finishWriting {
                    if escritor.status == .completed {
                        continuacion.resume(returning: url)
                    } else {
                        continuacion.resume(throwing: escritor.error ?? ErrorDeCaptura.noSeGuardo)
                    }
                }
            }
        }
    }

    private func limpiar() {
        escritor = nil
        entradaDeVideo = nil
        entradaDeAudio = nil
        adaptador = nil
        empezoAEscribir = false
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let imagen = frame.capturedImage
        let instante = frame.timestamp
        if grabando { escribir(imagen, en: CMTime(seconds: instante, preferredTimescale: 1_000_000)) }

        let posicion = frame.camera.transform.columns.3
        alMoverse?(SIMD3(posicion.x, posicion.y, posicion.z))

        guard !visionOcupada, instante - ultimaLectura >= Self.intervaloDeVision else { return }
        visionOcupada = true
        ultimaLectura = instante
        nonisolated(unsafe) let cuadro = imagen
        colaDeVision.async {
            let muestra = Self.detectar(en: cuadro, instante: instante)
            self.alDetectar?(muestra)
            self.cola.async { self.visionOcupada = false }
        }
    }

    func session(_ session: ARSession, didOutputAudioSampleBuffer audioSampleBuffer: CMSampleBuffer) {
        guard grabando, empezoAEscribir, let entradaDeAudio, entradaDeAudio.isReadyForMoreMediaData else { return }
        entradaDeAudio.append(audioSampleBuffer)
    }

    private static func detectar(en imagen: CVPixelBuffer, instante: TimeInterval) -> MuestraDePose? {
        let solicitud = VNDetectHumanBodyPoseRequest()
        let lector = VNImageRequestHandler(cvPixelBuffer: imagen, orientation: .right)
        guard (try? lector.perform([solicitud])) != nil else { return nil }
        let personas = (solicitud.results ?? []).map(ExtractorVision.articulaciones(de:))
        return ExtractorVision.elegirAtleta(entre: personas).map { MuestraDePose(timestamp: instante, articulaciones: $0) }
    }

    private func escribir(_ imagen: CVPixelBuffer, en instante: CMTime) {
        if escritor == nil { prepararEscritor(ancho: CVPixelBufferGetWidth(imagen), alto: CVPixelBufferGetHeight(imagen)) }
        guard let escritor, let entradaDeVideo, let adaptador else { return }
        if !empezoAEscribir {
            guard escritor.startWriting() else { return }
            escritor.startSession(atSourceTime: instante)
            empezoAEscribir = true
        }
        if entradaDeVideo.isReadyForMoreMediaData { adaptador.append(imagen, withPresentationTime: instante) }
    }

    private func prepararEscritor(ancho: Int, alto: Int) {
        let destino = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
        guard let nuevo = try? AVAssetWriter(outputURL: destino, fileType: .mov) else { return }
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: ancho,
            AVVideoHeightKey: alto
        ])
        video.expectsMediaDataInRealTime = true
        video.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: CGFloat(alto), ty: 0)
        let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 96_000
        ])
        audio.expectsMediaDataInRealTime = true
        guard nuevo.canAdd(video) else { return }
        nuevo.add(video)
        if nuevo.canAdd(audio) {
            nuevo.add(audio)
            entradaDeAudio = audio
        }
        escritor = nuevo
        entradaDeVideo = video
        adaptador = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: nil)
    }
}
