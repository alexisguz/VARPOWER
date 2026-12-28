import SwiftUI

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
