import SwiftUI

/// Pedido de recuperación de contraseña.
///
/// SIMULADO: la app guarda todo en el iPhone y todavía no tiene un servidor que mande mails, así que acá no se
/// envía nada ni se cambia ninguna contraseña. La pantalla deja armado el flujo (correo → aviso) para conectarlo
/// a un servicio de correo más adelante. El aviso es el mismo exista o no la cuenta, para no revelar quién está
/// registrado.
struct RecuperarContrasenaView: View {
    @State private var email = ""
    @State private var error: String?
    @State private var enviado = false

    let onVolver: () -> Void

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Button(action: onVolver) {
                    Image(systemName: "chevron.left")
                        .font(.headline)
                        .foregroundStyle(AppTheme.textPrimary)
                        .frame(width: 44, height: 44)
                        .background(AppTheme.cardBackground, in: Circle())
                }
                .accessibilityLabel("Volver al inicio de sesión")
                .padding(.top, 8)

                if enviado { confirmacion } else { formulario }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
        }
        .safeAreaInset(edge: .bottom) {
            Group {
                if enviado {
                    PrimaryButton(title: "Volver a iniciar sesión", action: onVolver)
                } else {
                    PrimaryButton(title: "Enviar enlace", action: enviar)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(AppTheme.background)
        }
    }

    private var formulario: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Recuperá tu contraseña")
                .font(.largeTitle.bold())
                .foregroundStyle(AppTheme.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 24)
            Text("Escribí el correo con el que te registraste y te enviamos un enlace para elegir una contraseña nueva.")
                .font(.body)
                .foregroundStyle(AppTheme.textSecondary)
            AppTextField(label: "Correo electrónico", placeholder: "nombre@correo.com", text: $email,
                         keyboard: .emailAddress, contentType: .emailAddress, error: error)
                .onChange(of: email) { if error != nil { error = nil } }
                .padding(.top, 8)
        }
    }

    private var confirmacion: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "envelope.badge")
                .font(.system(size: 44))
                .foregroundStyle(AppTheme.textoDeAcento)
                .accessibilityHidden(true)
                .padding(.top, 24)
            Text("Revisá tu correo")
                .font(.largeTitle.bold())
                .foregroundStyle(AppTheme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Si hay una cuenta con ese correo, te enviamos un enlace para elegir una contraseña nueva. Si no lo ves en unos minutos, mirá la carpeta de spam.")
                .font(.body)
                .foregroundStyle(AppTheme.textSecondary)
        }
    }

    private func enviar() {
        let correo = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if correo.isEmpty {
            error = "Completá este campo."
        } else if !ValidationService.isValidEmail(correo) {
            error = "El correo no es válido."
        } else {
            enviado = true
            AccessibilityNotification.Announcement("Revisá tu correo").post()
        }
    }
}

#Preview {
    RecuperarContrasenaView(onVolver: {})
}
