import SwiftUI

/// El video con los recuadros de lo que se siguió. Es el control para el atleta: si un recuadro se fue a otra
/// cosa, el resultado de las reglas que dependen de él no sirve.
struct VideoConMarcas: View {
    let reproductor: ReproductorDeAnalisis
    let modelo: ModeloDeBancaVisual

    var body: some View {
        ZStack {
            CapaDeVideo(player: reproductor.player)
            CapaDeMarcas(tiempo: reproductor.tiempo, tamañoDelVideo: reproductor.tamañoDelVideo, modelo: modelo)
        }
    }
}

/// Lo que se dibuja ENCIMA del video de la banca (sin el video): los recuadros seguidos, el recorrido de la barra y la velocidad.
struct CapaDeMarcas: View {
    let tiempo: TimeInterval
    let tamañoDelVideo: CGSize
    let modelo: ModeloDeBancaVisual
    var margenInferior: CGFloat = 130
    var escala: CGFloat = 1

    var body: some View {
        let recuadros = modelo.recuadros(en: tiempo)
        let disco = modelo.disco

        ZStack(alignment: .bottomLeading) {
            Canvas { contexto, tamaño in
                let video = Esqueleto.rectaDelVideo(tamaño: tamañoDelVideo, en: CGRect(origin: .zero, size: tamaño))
                for recuadro in recuadros {
                    let rectangulo = GeometriaDeMarcado.rectangulo(recuadro.caja, en: video)
                    let color = MarcarBancaView.color(recuadro.objeto)
                    // El disco cercano se marcó como círculo: se ve como círculo.
                    if recuadro.objeto.esCircular {
                        contexto.stroke(Path(ellipseIn: rectangulo), with: .color(color), lineWidth: 2 * escala)
                    } else {
                        contexto.stroke(Path(rectangulo), with: .color(color), lineWidth: 2 * escala)
                    }
                    let centro = CGRect(x: rectangulo.midX - 3 * escala, y: rectangulo.midY - 3 * escala, width: 6 * escala, height: 6 * escala)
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
                    .scaleEffect(escala, anchor: .bottomLeading)
                    .padding(.leading, 16 * escala)
                    .padding(.bottom, margenInferior)
            }
        }
    }
}
