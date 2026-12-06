import AVFoundation
import SwiftUI

/// Un cuadro del video para usar de portada. Se pide una sola vez, en segundo plano.
struct MiniaturaDelVideo: View {
    let url: URL
    /// Instante del cuadro; el comienzo suele ser una pared vacía, así que se pide uno cercano a la mitad.
    var instante: TimeInterval = 1

    @State private var imagen: UIImage?

    var body: some View {
        ZStack {
            Color.black
            if let imagen {
                Image(uiImage: imagen)
                    .resizable()
                    .scaledToFill()
                    .accessibilityHidden(true)
            }
        }
        .task(id: url) {
            let asset = AVURLAsset(url: url)
            let generador = AVAssetImageGenerator(asset: asset)
            generador.appliesPreferredTrackTransform = true
            generador.maximumSize = CGSize(width: 900, height: 900)
            if let resultado = try? await generador.image(at: CMTime(seconds: instante, preferredTimescale: 600)) {
                imagen = UIImage(cgImage: resultado.image)
            }
        }
    }
}

/// Un dato grande con su rótulo, para la fila de métricas del resultado.
struct MetricaDelResultado: View {
    let valor: String
    let unidad: String?
    let rotulo: String

    var body: some View {
        VStack(spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(valor)
                    .font(.title2.bold())
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                if let unidad {
                    Text(unidad)
                        .font(.footnote)
                        .foregroundStyle(AppTheme.textSecondary)
                }
            }
            .foregroundStyle(AppTheme.textPrimary)
            Text(rotulo)
                .font(.caption)
                .foregroundStyle(AppTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(rotulo): \(valor) \(unidad ?? "")")
    }
}
