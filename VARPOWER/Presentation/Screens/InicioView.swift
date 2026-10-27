import SwiftUI

/// Placeholder de la Pantalla de Inicio (Ilustración 8).
/// El detalle de estadísticas por bloque/mes se implementa junto con HU-007
/// (Registro histórico de levantamientos), en un sprint posterior.
struct InicioView: View {
    let atleta: Atleta
    let onCerrarSesion: () -> Void

    @State private var mostrandoImportar = false

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 20) {
                Text("Inicio")
                    .font(.title.bold())
                    .foregroundColor(AppTheme.accent)

                Text("¡Bienvenido, \(atleta.nombre)!")
                    .foregroundColor(AppTheme.textPrimary)

                Text("Acá va a ir el resumen de progreso e intentos (HU-002 en adelante).")
                    .multilineTextAlignment(.center)
                    .foregroundColor(AppTheme.textSecondary)
                    .padding(.horizontal, 32)

                PrimaryButton(title: "Importar video") { mostrandoImportar = true }
                    .padding(.horizontal, 32)

                Spacer()

                Button("Cerrar sesión", action: onCerrarSesion)
                    .foregroundColor(AppTheme.accent)
                    .padding(.bottom, 40)
            }
            .padding(.top, 60)
        }
        .sheet(isPresented: $mostrandoImportar) {
            ImportarVideoView(atleta: atleta)
        }
    }
}
