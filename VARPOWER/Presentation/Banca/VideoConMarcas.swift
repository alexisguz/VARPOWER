import SwiftUI

/// El video con los recuadros de lo que se siguió. Es el control para el atleta: si un recuadro se fue a otra
/// cosa, el resultado de las reglas que dependen de él no sirve.
struct VideoConMarcas: View {
    let reproductor: ReproductorDeAnalisis
    let modelo: ModeloDeBancaVisual

    var body: some View {
        // Se leen acá (y no dentro del Canvas) para que SwiftUI redibuje en cada cambio de instante.
        let recuadros = modelo.recuadros(en: reproductor.tiempo)
        let tamañoDelVideo = reproductor.tamañoDelVideo

        ZStack {
            CapaDeVideo(player: reproductor.player)
            Canvas { contexto, tamaño in
                let video = Esqueleto.rectaDelVideo(tamaño: tamañoDelVideo, en: CGRect(origin: .zero, size: tamaño))
                for recuadro in recuadros {
                    let rectangulo = GeometriaDeMarcado.rectangulo(recuadro.caja, en: video)
                    let color = MarcarBancaView.color(recuadro.objeto)
                    contexto.stroke(Path(rectangulo), with: .color(color), lineWidth: 2)
                    let centro = CGRect(x: rectangulo.midX - 3, y: rectangulo.midY - 3, width: 6, height: 6)
                    contexto.fill(Path(ellipseIn: centro), with: .color(color))
                }
            }
            .allowsHitTesting(false)
        }
    }
}
