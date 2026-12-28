import AVFoundation
import SwiftUI
import Vision

final class VistaDeVideo: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var capa: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct CapaDeVideo: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> VistaDeVideo {
        let vista = VistaDeVideo()
        vista.backgroundColor = .black
        vista.capa.videoGravity = .resizeAspect
        vista.capa.player = player
        return vista
    }

    func updateUIView(_ vista: VistaDeVideo, context: Context) {
        vista.capa.player = player
    }
}

@MainActor
final class MemoriaDeAngulos {
    private var clave: [Double] = []
    private var serie = SerieDeAngulos.vacia

    func serie(de modelo: ModeloDeAnalisisVisual, aspecto: Double) -> SerieDeAngulos {
        let actual: [Double] = [aspecto, Double(modelo.fotogramas.count), modelo.fotogramas.last?.timestamp ?? 0, modelo.lado == .izquierdo ? 0 : 1]
        if actual != clave {
            serie = modelo.angulos(aspecto: aspecto)
            clave = actual
        }
        return serie
    }
}

struct VideoConEsqueleto: View {
    let reproductor: ReproductorDeAnalisis
    let modelo: ModeloDeAnalisisVisual

    @State private var memoria = MemoriaDeAngulos()

    var body: some View {
        let tamañoDelVideo = reproductor.tamañoDelVideo
        let aspecto = tamañoDelVideo.height > 0 ? tamañoDelVideo.width / tamañoDelVideo.height : 0
        ZStack {
            CapaDeVideo(player: reproductor.player)
            CapaDelEsqueleto(
                tiempo: reproductor.tiempo,
                tamañoDelVideo: tamañoDelVideo,
                modelo: modelo,
                angulos: aspecto > 0 ? memoria.serie(de: modelo, aspecto: aspecto) : .vacia
            )
        }
    }
}

struct CapaDelEsqueleto: View {
    let tiempo: TimeInterval
    let tamañoDelVideo: CGSize
    let modelo: ModeloDeAnalisisVisual
    let angulos: SerieDeAngulos
    var margenInferior: CGFloat = 130
    var escala: CGFloat = 1

    var body: some View {
        let muestra = modelo.muestra(cercaDe: tiempo)
        let enElTramo = modelo.estaEnElTramo(tiempo)
        let disco = modelo.disco

        ZStack(alignment: .bottomLeading) {
            Canvas { contexto, tamaño in
                let recta = Esqueleto.rectaDelVideo(tamaño: tamañoDelVideo, en: CGRect(origin: .zero, size: tamaño))
                if let disco {
                    DibujoDeLaBarra.recorrido(disco, hasta: tiempo, en: recta, contexto: &contexto)
                    DibujoDeLaBarra.velocidadEnVivo(disco, en: tiempo, recta: recta, contexto: &contexto)
                }
                guard let muestra else { return }
                let color: Color = enElTramo ? Color(red: 0.25, green: 0.85, blue: 0.55) : Color(white: 0.8)

                for hueso in Esqueleto.huesos(de: muestra) {
                    var camino = Path()
                    camino.move(to: Esqueleto.punto(hueso.desde, en: recta))
                    camino.addLine(to: Esqueleto.punto(hueso.hasta, en: recta))
                    contexto.stroke(camino, with: .color(color.opacity(0.35 + 0.65 * Double(hueso.confianza))), style: StrokeStyle(lineWidth: 1.5 * escala, lineCap: .round))
                }
                for punto in Esqueleto.puntos(de: muestra) {
                    let centro = Esqueleto.punto(punto.ubicacion, en: recta)
                    let radio: CGFloat = 4.5 * escala
                    let borde: Color = punto.confianza < 0.5 ? .orange : .white
                    contexto.stroke(Path(ellipseIn: CGRect(x: centro.x - radio, y: centro.y - radio, width: radio * 2, height: radio * 2)), with: .color(borde), lineWidth: 1.5 * escala)
                }
                dibujarAngulos(de: muestra, serie: angulos, en: tiempo, recta: recta, contexto: &contexto)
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

    private func dibujarAngulos(de muestra: MuestraDePose, serie: SerieDeAngulos, en tiempo: TimeInterval, recta: CGRect, contexto: inout GraphicsContext) {
        let lado = serie.lado
        let medidos = serie.angulos(en: tiempo)
        func punto(_ nombre: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
            guard let detectado = muestra.articulaciones[nombre], Double(detectado.confianza) >= MedidorDeAngulos.confianzaMinima else { return nil }
            return Esqueleto.punto(detectado.ubicacion, en: recta)
        }
        let hombro = punto(lado == .izquierdo ? .leftShoulder : .rightShoulder)
        let cadera = punto(lado == .izquierdo ? .leftHip : .rightHip)
        let rodilla = punto(lado == .izquierdo ? .leftKnee : .rightKnee)
        let tobillo = punto(lado == .izquierdo ? .leftAnkle : .rightAnkle)

        if let grados = medidos.cadera, let hombro, let cadera, let rodilla {
            Self.dibujarAngulo(grados, vertice: cadera, a: hombro, b: rodilla, contexto: &contexto)
        }
        if let grados = medidos.rodilla, let cadera, let rodilla, let tobillo {
            Self.dibujarAngulo(grados, vertice: rodilla, a: cadera, b: tobillo, contexto: &contexto)
        }
    }

    private static func dibujarAngulo(_ grados: Double, vertice: CGPoint, a: CGPoint, b: CGPoint, contexto: inout GraphicsContext) {
        let direccionA = atan2(a.y - vertice.y, a.x - vertice.x)
        let direccionB = atan2(b.y - vertice.y, b.x - vertice.x)
        var diferencia = direccionB - direccionA
        while diferencia > .pi { diferencia -= 2 * .pi }
        while diferencia <= -.pi { diferencia += 2 * .pi }

        let radio: CGFloat = 16
        var arco = Path()
        for paso in 0...12 {
            let angulo = direccionA + diferencia * Double(paso) / 12
            let punto = CGPoint(x: vertice.x + radio * cos(angulo), y: vertice.y + radio * sin(angulo))
            if paso == 0 { arco.move(to: punto) } else { arco.addLine(to: punto) }
        }
        contexto.stroke(arco, with: .color(.white), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

        let medio = direccionA + diferencia / 2
        let etiqueta = CGPoint(x: vertice.x + 34 * cos(medio), y: vertice.y + 34 * sin(medio))
        DibujoDeLaBarra.etiqueta("\(Int(grados.rounded()))°", en: etiqueta, tamaño: .caption2.bold(), contexto: &contexto)
    }
}
