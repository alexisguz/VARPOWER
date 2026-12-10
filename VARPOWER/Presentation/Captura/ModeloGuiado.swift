import AVFoundation
import Observation
import SwiftUI
import simd

/// El modo guiado: qué se ve del atleta, a qué distancia está la marca y el reloj de la grabación.
@MainActor
@Observable
final class ModeloGuiado {
    var tipo: TipoLevantamiento = .sentadilla {
        didSet { evaluar() }
    }
    private(set) var muestra: MuestraDePose?
    private(set) var encuadre = EncuadreEstable()
    private(set) var control = ControlDeCaptura()
    private(set) var segundosGrabados: TimeInterval = 0
    /// Metros desde el iPhone hasta la marca del piso (nil hasta que se la ubica).
    private(set) var distancia: Double?
    var mensajeDeError: String?

    let camara = CamaraGuiada()
    var alGrabar: ((URL) -> Void)?

    private var marca: SIMD3<Float>?
    private var camaraEn: SIMD3<Float>?
    private var reloj: Task<Void, Never>?

    func iniciar() {
        camara.alDetectar = { [weak self] muestra in
            Task { @MainActor [weak self] in self?.recibir(muestra) }
        }
        camara.alMoverse = { [weak self] posicion in
            Task { @MainActor [weak self] in self?.movio(posicion) }
        }
        camara.iniciar(conAudio: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized)
    }

    func cerrar() {
        reloj?.cancel()
        control.volverAListo()
        camara.detener()
    }

    func ubicarMarca(en posicion: SIMD3<Float>) {
        marca = posicion
        actualizarDistancia()
    }

    func tocarBoton() {
        switch control.tocarBoton() {
        case .empezarAGrabar:
            camara.empezarAGrabar()
            segundosGrabados = 0
            let inicio = Date()
            AccessibilityNotification.Announcement("Grabando").post()
            reloj = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled else { return }
                    self?.segundosGrabados = Date().timeIntervalSince(inicio)
                }
            }
        case .detener:
            reloj?.cancel()
            Task {
                do {
                    let archivo = try await camara.detenerGrabacion()
                    AccessibilityNotification.Announcement("Grabación terminada").post()
                    camara.detener()
                    alGrabar?(archivo)
                } catch {
                    mensajeDeError = "No se pudo guardar la grabación. Probá de nuevo."
                }
            }
        }
    }

    private func recibir(_ nueva: MuestraDePose?) {
        muestra = nueva
        evaluar()
    }

    private func evaluar() {
        let fotograma = muestra.flatMap { TraductorDePose.fotograma(de: $0) }
        let anterior = encuadre.actual
        encuadre.recibir(EncuadreDelAtleta.evaluar(fotograma, tipo: tipo))
        if encuadre.actual != anterior, !control.estaGrabando {
            AccessibilityNotification.Announcement(encuadre.actual.mensaje).post()
        }
    }

    private func movio(_ posicion: SIMD3<Float>) {
        camaraEn = posicion
        actualizarDistancia()
    }

    private func actualizarDistancia() {
        guard let marca, let camaraEn else { return }
        // Distancia sobre el piso, sin contar la altura del iPhone.
        let metros = Double(simd_distance(SIMD2(marca.x, marca.z), SIMD2(camaraEn.x, camaraEn.z)))
        let redondeada = (metros * 10).rounded() / 10
        if redondeada != distancia { distancia = redondeada }
    }
}
