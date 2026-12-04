import SwiftUI

/// La primera pantalla: un video de levantamientos arriba, de borde a borde, que se funde con el fondo, y debajo
/// la marca, la frase y el botón Comenzar.
struct EntradaView: View {
    let onComenzar: () -> Void

    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    @Environment(\.scenePhase) private var faseDeLaApp

    private let urlDelVideo = Bundle.main.url(forResource: "VideoDeBienvenida", withExtension: "mp4")

    var body: some View {
        GeometryReader { geo in
            let altoDelVideo = geo.size.height * 0.56 + geo.safeAreaInsets.top
            ZStack(alignment: .top) {
                AppTheme.background.ignoresSafeArea()
                video
                    .frame(width: geo.size.width, height: altoDelVideo)
                    .clipped()
                    .overlay(alignment: .bottom) { desvanecido }
                    .ignoresSafeArea(edges: .top)
                    .accessibilityHidden(true)

                VStack(spacing: 12) {
                    Spacer(minLength: 0)
                    Text("Bienvenido a")
                        .font(.title3)
                        .foregroundStyle(AppTheme.textSecondary)
                    MarcaVarpower(grande: true)
                    Text("Precisión que levanta tu rendimiento.")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(AppTheme.textSecondary)
                    Spacer(minLength: 0)
                    PrimaryButton(title: "Comenzar", action: onComenzar)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 24)
                .padding(.top, altoDelVideo - geo.safeAreaInsets.top)
            }
        }
    }

    @ViewBuilder
    private var video: some View {
        if let urlDelVideo {
            // Con "Reducir movimiento" activado, o con la app en segundo plano, el video queda quieto.
            VideoEnBucle(url: urlDelVideo, pausado: sinMovimiento || faseDeLaApp != .active)
        } else {
            AppTheme.cardBackground
        }
    }

    /// Funde el borde de abajo del video con el fondo, para que el texto se lea sobre un fondo liso.
    private var desvanecido: some View {
        LinearGradient(
            colors: [AppTheme.background.opacity(0), AppTheme.background],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 140)
    }
}

#Preview {
    EntradaView(onComenzar: {})
}
