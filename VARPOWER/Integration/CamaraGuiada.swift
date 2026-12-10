import ARKit
import AVFoundation
import Vision

/// La cámara del modo guiado. ARKit maneja la cámara (y sigue el piso para las guías en 3D); Vision, el MISMO
/// detector que usa el análisis, mira los mismos cuadros. Lo que se graba es la imagen limpia, sin dibujos.
///
/// `ARSession` y `AVCaptureSession` no pueden usar la cámara a la vez: antes de iniciar hay que detener la otra.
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

    /// Cada lectura de Vision (unas 10 por segundo). nil = no hay nadie. Llega en una cola propia.
    var alDetectar: (@Sendable (MuestraDePose?) -> Void)?
    /// La posición de la cámara en el mundo, para medir la distancia a la marca del piso.
    var alMoverse: (@Sendable (SIMD3<Float>) -> Void)?

    private static let intervaloDeVision: TimeInterval = 0.1

    static var disponible: Bool { ARWorldTrackingConfiguration.isSupported }

    /// Cuadros por segundo del formato elegido (60 si el iPhone lo permite).
    static var formato: ARConfiguration.VideoFormat? {
        let formatos = ARWorldTrackingConfiguration.supportedVideoFormats
        // 16:9 como la cámara normal, hasta 1920 de ancho (más resolución no mejora la detección y pesa más).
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
                // Se salió a mitad de una grabación: se descarta.
                escritor.cancelWriting()
                self.limpiar()
            }
            AudioDeLaApp.paraReproducir()
        }
    }

    func empezarAGrabar() {
        cola.async { self.grabando = true }
    }

    /// Cierra el archivo y lo devuelve (temporal, en la carpeta de la app).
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

    // MARK: - ARSessionDelegate (corre en `cola`)

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let imagen = frame.capturedImage
        let instante = frame.timestamp
        if grabando { escribir(imagen, en: CMTime(seconds: instante, preferredTimescale: 1_000_000)) }

        let posicion = frame.camera.transform.columns.3
        alMoverse?(SIMD3(posicion.x, posicion.y, posicion.z))

        guard !visionOcupada, instante - ultimaLectura >= Self.intervaloDeVision else { return }
        visionOcupada = true
        ultimaLectura = instante
        // Solo se retiene la imagen (nunca el ARFrame entero) y de a una por vez.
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
        // La cámara entrega la imagen acostada: el iPhone está en vertical.
        let lector = VNImageRequestHandler(cvPixelBuffer: imagen, orientation: .right)
        guard (try? lector.perform([solicitud])) != nil else { return nil }
        let personas = (solicitud.results ?? []).map(ExtractorVision.articulaciones(de:))
        return ExtractorVision.elegirAtleta(entre: personas).map { MuestraDePose(timestamp: instante, articulaciones: $0) }
    }

    // MARK: - Escritura del video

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
        // Igual que los videos verticales de la cámara del iPhone: acostados, con un giro de 90°.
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
