import SwiftUI

/// El video con los recuadros de lo que se siguió. Es el control para el atleta: si un recuadro se fue a otra
/// cosa, el resultado de las reglas que dependen de él no sirve.
struct VideoConMarcas: View {
    let reproductor: ReproductorDeAnalisis
    let modelo: ModeloDeBancaVisual

    var body: some View {
        // Se leen acá (y no dentro del Canvas) para que SwiftUI redibuje en cada cambio de instante.
        let tiempo = reproductor.tiempo
        let recuadros = modelo.recuadros(en: tiempo)
        let tamañoDelVideo = reproductor.tamañoDelVideo
        let disco = modelo.disco

        ZStack(alignment: .bottomLeading) {
            CapaDeVideo(player: reproductor.player)
            Canvas { contexto, tamaño in
                let video = Esqueleto.rectaDelVideo(tamaño: tamañoDelVideo, en: CGRect(origin: .zero, size: tamaño))
                for recuadro in recuadros {
                    let rectangulo = GeometriaDeMarcado.rectangulo(recuadro.caja, en: video)
                    let color = MarcarBancaView.color(recuadro.objeto)
                    // El disco cercano se marcó como círculo: se ve como círculo.
                    if recuadro.objeto.esCircular {
                        contexto.stroke(Path(ellipseIn: rectangulo), with: .color(color), lineWidth: 2)
                    } else {
                        contexto.stroke(Path(rectangulo), with: .color(color), lineWidth: 2)
                    }
                    let centro = CGRect(x: rectangulo.midX - 3, y: rectangulo.midY - 3, width: 6, height: 6)
                    contexto.fill(Path(ellipseIn: centro), with: .color(color))
                }
                if let disco {
                    DibujoDeLaBarra.recorrido(disco, hasta: tiempo, en: video, contexto: &contexto)
                    DibujoDeLaBarra.velocidadEnVivo(disco, en: tiempo, recta: video, contexto: &contexto)
                }
            }
            .allowsHitTesting(false)

            if let velocidad = disco?.velocidad, tiempo >= velocidad.fin {
                InsigniaDeVelocidadMedia(velocidad: velocidad)
                    .padding(10)
            }
        }
    }
}
