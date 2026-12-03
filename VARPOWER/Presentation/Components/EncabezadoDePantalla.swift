import SwiftUI

/// El título de una pantalla de pasos (recortar, marcar, ver el análisis) con su botón de salida a la derecha.
struct EncabezadoDePantalla: View {
    let titulo: String
    let accion: String
    let onAccion: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(titulo)
                .font(.title3.bold())
                .foregroundStyle(AppTheme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            SecondaryTextButton(title: accion, action: onAccion)
        }
    }
}
