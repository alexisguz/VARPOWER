import SwiftUI
import CoreData

struct LoginView: View {
    @Environment(\.managedObjectContext) private var context

    @State private var email = ""
    @State private var password = ""
    @State private var errorMessage: String?

    let onLoginExitoso: (Atleta) -> Void
    let onIrARegistro: () -> Void

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 20) {
                Spacer().frame(height: 40)

                Text("Inicia Sesión")
                    .font(.title2.bold())
                    .foregroundColor(AppTheme.accent)
                Text("Bienvenido")
                    .font(.title3.bold())
                    .foregroundColor(AppTheme.textPrimary)
                Text("\"Precisión que levanta tu rendimiento.\"")
                    .font(.footnote)
                    .foregroundColor(AppTheme.textSecondary)

                VStack(spacing: 14) {
                    AppTextField(placeholder: "Usuario o mail", text: $email, keyboard: .emailAddress)
                    AppTextField(placeholder: "Contraseña", text: $password, isSecure: true)
                }
                .padding(.top, 16)

                if let errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.red)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                }

                PrimaryButton(title: "Iniciar Sesión", action: iniciarSesion)

                Button("¿No tenés una cuenta? Registrate", action: onIrARegistro)
                    .foregroundColor(AppTheme.accent)
                    .padding(.top, 8)

                Spacer()
            }
            .padding(.horizontal, 24)
        }
    }

    private func iniciarSesion() {
        errorMessage = nil
        let service = AuthService(context: context)
        do {
            let atleta = try service.iniciarSesion(email: email, password: password)
            onLoginExitoso(atleta)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    LoginView(onLoginExitoso: { _ in }, onIrARegistro: {})
        .environment(\.managedObjectContext, PersistenceController.shared.container.viewContext)
}
