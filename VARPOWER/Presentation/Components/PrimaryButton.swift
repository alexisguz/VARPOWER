import SwiftUI

/// El botón principal de una pantalla (uno solo por pantalla): relleno, con letra blanca sobre un rojo que llega a 5,5:1.
struct PrimaryButton: View {
    let title: String
    var icono: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                if let icono { Image(systemName: icono) }
            }
            .font(.headline)
            .foregroundStyle(AppTheme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(AppTheme.botonPrincipal)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}

/// Segunda acción de una pantalla cuando hay dos del mismo peso: con contorno, sin relleno.
struct SecondaryButton: View {
    let title: String
    var icono: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                if let icono { Image(systemName: icono) }
            }
            .font(.headline)
            .foregroundStyle(AppTheme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(AppTheme.bordeDeCampo, lineWidth: 1.5))
        }
    }
}

/// Acción secundaria de una pantalla (cancelar, volver, ir a otra pantalla): solo texto, con zona táctil de 44 pt.
struct SecondaryTextButton: View {
    let title: String
    var icono: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icono { Image(systemName: icono).accessibilityHidden(true) }
                Text(title)
            }
            .font(.body)
            .foregroundStyle(AppTheme.textoDeAcento)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
    }
}
