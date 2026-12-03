import Testing
@testable import VARPOWER

@Suite("Control de la captura")
struct ControlDeCapturaTests {

    @Test("Tocar el botón graba al instante y volver a tocarlo detiene")
    func grabarYDetener() {
        var control = ControlDeCaptura()
        #expect(control.fase == .listo)
        #expect(control.tocarBoton() == .empezarAGrabar)
        #expect(control.fase == .grabando && control.estaGrabando)
        #expect(control.tocarBoton() == .detener)
        #expect(control.fase == .listo)
    }

    @Test("Si la grabación termina sola, vuelve a estar listo")
    func terminaSola() {
        var control = ControlDeCaptura()
        _ = control.tocarBoton()
        control.volverAListo()
        #expect(control.fase == .listo)
    }

    @Test("La duración se muestra como minutos y segundos, sin límite", arguments: [
        (0.0, "0:00"), (8.9, "0:08"), (65.0, "1:05"), (3725.0, "62:05"), (-3.0, "0:00")
    ])
    func formato(segundos: Double, esperado: String) {
        #expect(ControlDeCaptura.formatear(segundos) == esperado)
    }
}
