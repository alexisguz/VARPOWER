import Foundation
import Observation
import SwiftUI

/// Une la cámara con `ControlDeCaptura`: pide los permisos y lleva el reloj de la grabación.
@MainActor
@Observable
final class ModeloDeCaptura {
    /// nil mientras se piden los permisos y se arma la cámara.
    private(set) var disponibilidad: DisponibilidadDeCamara?
    private(set) var control = ControlDeCaptura()
    private(set) var segundosGrabados: TimeInterval = 0
    var mensajeDeError: String?
    /// Lentes de la cámara trasera (vacío si hay uno solo y no hay nada que elegir).
    private(set) var lentes: [LenteDeCamara] = []
    private(set) var lenteElegido: String?
    private(set) var esFrontal = false
    /// Cuadros por segundo con que se graba (0 hasta que la cámara está lista).
    private(set) var cuadrosPorSegundo = 0
    private var ultimoLenteTrasero: String?

    let camara = CamaraDeCaptura()
    /// Recibe el video grabado (archivo temporal propio de la app).
    var alGrabar: ((URL) -> Void)?

    private var tareaDelReloj: Task<Void, Never>?
    private var inicioDeLaGrabacion: Date?

    func preparar() async {
        guard disponibilidad == nil else { return }
        camara.alTerminarSolo = { resultado in
            Task { @MainActor [weak self] in self?.terminoSola(resultado) }
        }
        disponibilidad = await camara.preparar()
        if disponibilidad == .lista {
            let todos = CamaraDeCaptura.lentesTraseros()
            lentes = todos.count > 1 ? todos : []
            lenteElegido = camara.idDelLenteActual
            ultimoLenteTrasero = lenteElegido
            cuadrosPorSegundo = Int(camara.cuadrosPorSegundo)
            camara.iniciar()
        }
    }

    var puedeVoltear: Bool { CamaraDeCaptura.idDeLaCamaraFrontal() != nil }

    func elegirLente(_ lente: LenteDeCamara) {
        guard control.fase == .listo, !esFrontal, lente.id != lenteElegido else { return }
        lenteElegido = lente.id
        ultimoLenteTrasero = lente.id
        Task {
            await camara.usar(dispositivoID: lente.id)
            cuadrosPorSegundo = Int(camara.cuadrosPorSegundo)
        }
    }

    func voltear() {
        guard control.fase == .listo else { return }
        if esFrontal {
            guard let id = ultimoLenteTrasero else { return }
            esFrontal = false
            lenteElegido = id
            Task {
                await camara.usar(dispositivoID: id)
                cuadrosPorSegundo = Int(camara.cuadrosPorSegundo)
            }
        } else if let id = CamaraDeCaptura.idDeLaCamaraFrontal() {
            esFrontal = true
            lenteElegido = id
            Task {
                await camara.usar(dispositivoID: id)
                cuadrosPorSegundo = Int(camara.cuadrosPorSegundo)
            }
        }
    }

    func tocarBoton() {
        manejar(control.tocarBoton())
    }

    /// Al cerrar la pantalla: si se estaba grabando, esa grabación se descarta.
    func cerrar() {
        tareaDelReloj?.cancel()
        if control.estaGrabando {
            Task {
                if let archivo = try? await camara.detenerGrabacion() { try? FileManager.default.removeItem(at: archivo) }
            }
        }
        control.volverAListo()
        camara.detenerSesion()
    }

    // MARK: - Interno

    private func manejar(_ orden: ControlDeCaptura.Orden) {
        switch orden {
        case .empezarAGrabar:
            camara.empezarAGrabar()
            segundosGrabados = 0
            inicioDeLaGrabacion = Date()
            anunciar("Grabando")
            tareaDelReloj?.cancel()
            tareaDelReloj = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled, let self, let inicio = self.inicioDeLaGrabacion else { return }
                    self.segundosGrabados = Date().timeIntervalSince(inicio)
                }
            }
        case .detener:
            tareaDelReloj?.cancel()
            Task { await finalizar() }
        }
    }

    private func finalizar() async {
        do {
            let archivo = try await camara.detenerGrabacion()
            anunciar("Grabación terminada")
            alGrabar?(archivo)
        } catch {
            mensajeDeError = "No se pudo guardar la grabación. Probá de nuevo."
        }
    }

    private func terminoSola(_ resultado: Result<URL, Error>) {
        tareaDelReloj?.cancel()
        control.volverAListo()
        switch resultado {
        case .success(let archivo):
            alGrabar?(archivo)
        case .failure:
            mensajeDeError = "La grabación se interrumpió y no se pudo guardar. Revisá el espacio libre del iPhone."
        }
    }

    private func anunciar(_ texto: String) {
        AccessibilityNotification.Announcement(texto).post()
    }
}
