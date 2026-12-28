import AVFoundation

nonisolated enum DisponibilidadDeCamara: Equatable {
    case lista
    case sinPermiso
    case sinCamara
}

nonisolated struct LenteDeCamara: Identifiable, Equatable, Sendable {
    let id: String
    let etiqueta: String
}

nonisolated enum ErrorDeCaptura: Error {
    case noSeGuardo
}

nonisolated final class CamaraDeCaptura: NSObject, AVCaptureFileOutputRecordingDelegate, @unchecked Sendable {
    let sesion = AVCaptureSession()
    private let salida = AVCaptureMovieFileOutput()
    private let cola = DispatchQueue(label: "varpower.captura")
    private var esperandoElFin: CheckedContinuation<URL, Error>?
    private var configurada = false
    private var entradaDeVideo: AVCaptureDeviceInput?
    private var fpsElegidos: Double = 30
    private var conMicrofono = false

    var cuadrosPorSegundo: Double { cola.sync { fpsElegidos } }

    static let fpsDeseados: Double = 60

    var alTerminarSolo: (@Sendable (Result<URL, Error>) -> Void)?

    func preparar() async -> DisponibilidadDeCamara {
        guard AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil else { return .sinCamara }
        guard await Self.permiso(para: .video) else { return .sinPermiso }
        let conAudio = await Self.permiso(para: .audio)
        return await withCheckedContinuation { continuacion in
            cola.async {
                self.configurar(conAudio: conAudio)
                self.ajustarCuadrosPorSegundo()
                continuacion.resume(returning: self.configurada ? .lista : .sinCamara)
            }
        }
    }

    private static func permiso(para tipo: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: tipo) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: tipo)
        default: return false
        }
    }

    private func configurar(conAudio: Bool) {
        guard !configurada else { return }
        sesion.automaticallyConfiguresApplicationAudioSession = false
        conMicrofono = conAudio
        if conAudio { AudioDeLaApp.paraGrabar() } else { AudioDeLaApp.paraReproducir() }
        guard let camara = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let entrada = try? AVCaptureDeviceInput(device: camara) else { return }
        sesion.beginConfiguration()
        defer { sesion.commitConfiguration() }
        sesion.sessionPreset = sesion.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .high
        guard sesion.canAddInput(entrada), sesion.canAddOutput(salida) else { return }
        sesion.addInput(entrada)
        entradaDeVideo = entrada
        if conAudio, let microfono = AVCaptureDevice.default(for: .audio),
           let entradaDeAudio = try? AVCaptureDeviceInput(device: microfono), sesion.canAddInput(entradaDeAudio) {
            sesion.addInput(entradaDeAudio)
        }
        sesion.addOutput(salida)
        ponerVertical()
        configurada = true
    }

    private func ponerVertical() {
        if let conexion = salida.connection(with: .video), conexion.isVideoRotationAngleSupported(90) {
            conexion.videoRotationAngle = 90
        }
    }

    var idDelLenteActual: String? { cola.sync { entradaDeVideo?.device.uniqueID } }

    static func lentesTraseros() -> [LenteDeCamara] {
        let busqueda = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera, .builtInTelephotoCamera],
            mediaType: .video, position: .back)
        guard let principal = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else { return [] }
        func tangente(_ d: AVCaptureDevice) -> Double { tan(Double(d.activeFormat.videoFieldOfView) * .pi / 360) }
        return busqueda.devices
            .map { ($0, tangente(principal) / tangente($0)) }
            .sorted { $0.1 < $1.1 }
            .map { LenteDeCamara(id: $0.0.uniqueID, etiqueta: etiqueta(del: $0.1)) }
    }

    private static func etiqueta(del aumento: Double) -> String {
        let redondeado = (aumento * 2).rounded() / 2
        if redondeado == redondeado.rounded() { return "\(Int(redondeado))×" }
        return "\(redondeado)".replacingOccurrences(of: ".", with: ",") + "×"
    }

    static func idDeLaCamaraFrontal() -> String? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)?.uniqueID
    }

    func usar(dispositivoID: String) async {
        await withCheckedContinuation { continuacion in
            cola.async {
                self.cambiarEntrada(a: dispositivoID)
                continuacion.resume()
            }
        }
    }

    private func cambiarEntrada(a id: String) {
        guard !salida.isRecording, let nuevo = AVCaptureDevice(uniqueID: id),
              let nuevaEntrada = try? AVCaptureDeviceInput(device: nuevo) else { return }
        sesion.beginConfiguration()
        if let vieja = entradaDeVideo { sesion.removeInput(vieja) }
        if sesion.canAddInput(nuevaEntrada) {
            sesion.addInput(nuevaEntrada)
            entradaDeVideo = nuevaEntrada
        } else if let vieja = entradaDeVideo, sesion.canAddInput(vieja) {
            sesion.addInput(vieja)
        }
        sesion.sessionPreset = sesion.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .high
        sesion.commitConfiguration()
        ponerVertical()
        ajustarCuadrosPorSegundo()
    }

    private func ajustarCuadrosPorSegundo() {
        guard let dispositivo = entradaDeVideo?.device else { return }
        for objetivo in [Self.fpsDeseados, 30] {
            let formato = dispositivo.formats.first { formato in
                let medidas = CMVideoFormatDescriptionGetDimensions(formato.formatDescription)
                return medidas.width == 1920 && medidas.height == 1080
                    && formato.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= objetivo && objetivo <= $0.maxFrameRate }
            }
            guard let formato, (try? dispositivo.lockForConfiguration()) != nil else { continue }
            dispositivo.activeFormat = formato
            let duracion = CMTime(value: 1, timescale: CMTimeScale(objetivo))
            dispositivo.activeVideoMinFrameDuration = duracion
            dispositivo.activeVideoMaxFrameDuration = duracion
            dispositivo.unlockForConfiguration()
            fpsElegidos = objetivo
            ponerVertical()
            return
        }
        let duracion = dispositivo.activeVideoMinFrameDuration
        fpsElegidos = duracion.seconds > 0 ? (1 / duracion.seconds).rounded() : 30
    }

    func iniciar() {
        cola.async { if !self.sesion.isRunning { self.sesion.startRunning() } }
    }

    func pausar() async {
        await withCheckedContinuation { continuacion in
            cola.async {
                if self.sesion.isRunning { self.sesion.stopRunning() }
                continuacion.resume()
            }
        }
    }

    func reanudar() {
        cola.async {
            if self.conMicrofono { AudioDeLaApp.paraGrabar() }
            if !self.sesion.isRunning { self.sesion.startRunning() }
        }
    }

    func detenerSesion() {
        cola.async {
            if self.sesion.isRunning { self.sesion.stopRunning() }
            AudioDeLaApp.paraReproducir()
        }
    }

    func empezarAGrabar() {
        let destino = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
        cola.async {
            guard self.sesion.isRunning, !self.salida.isRecording else { return }
            self.salida.startRecording(to: destino, recordingDelegate: self)
        }
    }

    func detenerGrabacion() async throws -> URL {
        try await withCheckedThrowingContinuation { continuacion in
            cola.async {
                guard self.salida.isRecording else {
                    continuacion.resume(throwing: ErrorDeCaptura.noSeGuardo)
                    return
                }
                self.esperandoElFin = continuacion
                self.salida.stopRecording()
            }
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo url: URL, from connections: [AVCaptureConnection], error: Error?) {
        let sePudoGuardar = (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? (error == nil)
        let resultado: Result<URL, Error> = sePudoGuardar ? .success(url) : .failure(error ?? ErrorDeCaptura.noSeGuardo)
        cola.async {
            if let continuacion = self.esperandoElFin {
                self.esperandoElFin = nil
                continuacion.resume(with: resultado)
            } else {
                self.alTerminarSolo?(resultado)
            }
        }
    }
}
