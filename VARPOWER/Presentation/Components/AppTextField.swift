import SwiftUI

/// Campo de texto con su etiqueta siempre visible arriba (el placeholder solo da un ejemplo), el error al lado del
/// campo con ícono y texto, y en las contraseñas un botón para mostrarla.
struct AppTextField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var keyboard: UIKeyboardType = .default
    var contentType: UITextContentType?
    var autocapitalization: TextInputAutocapitalization = .never
    /// Texto fijo al final del campo, por ejemplo la unidad ("kg").
    var sufijo: String?
    var error: String?

    @State private var mostrando = false
    @FocusState private var enfocado: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AppTheme.textPrimary)

            HStack(spacing: 0) {
                campo
                    .focused($enfocado)
                    .textContentType(contentType)
                    .font(.body)
                    .foregroundStyle(AppTheme.textPrimary)
                    .padding(.leading, 14)
                    .frame(minHeight: 48)
                if let sufijo {
                    Text(sufijo)
                        .font(.body)
                        .foregroundStyle(AppTheme.textSecondary)
                        .padding(.horizontal, 14)
                        .accessibilityHidden(true)
                }
                if isSecure {
                    Button { mostrando.toggle() } label: {
                        Image(systemName: mostrando ? "eye.slash" : "eye")
                            .foregroundStyle(AppTheme.textSecondary)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(mostrando ? "Ocultar contraseña" : "Mostrar contraseña")
                }
            }
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(colorDelBorde, lineWidth: error != nil || enfocado ? 2 : 1.5))

            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textoDeAcento)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: error) { _, nuevo in
            if let nuevo { AccessibilityNotification.Announcement(nuevo).post() }
        }
    }

    @ViewBuilder
    private var campo: some View {
        let indicacion = Text(placeholder).foregroundStyle(AppTheme.textoDeAyuda)
        if isSecure && !mostrando {
            SecureField(label, text: $text, prompt: indicacion)
        } else {
            TextField(label, text: $text, prompt: indicacion)
                .keyboardType(keyboard)
                .textInputAutocapitalization(autocapitalization)
                .autocorrectionDisabled()
        }
    }

    private var colorDelBorde: Color {
        if error != nil { return AppTheme.accent }
        return enfocado ? AppTheme.textPrimary : AppTheme.bordeDeCampo
    }
}
