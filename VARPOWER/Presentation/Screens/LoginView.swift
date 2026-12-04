import SwiftUI
import CoreData

struct LoginView: View {
    @Environment(\.managedObjectContext) private var context

    @State private var email = ""
    @State private var password = ""
    @State private var errorDelCorreo: String?
    @State private var errorDeLaContraseña: String?

    let onLoginExitoso: (Atleta) -> Void
    let onIrARegistro: () -> Void
    let onOlvideLaContraseña: () -> Void

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    MarcaVarpower()
                        .padding(.bottom, 24)

                    Text("Iniciá sesión")
                        .font(.title.bold())
                        .foregroundStyle(AppTheme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("Precisión que levanta tu rendimiento.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textSecondary)
                        .padding(.top, 4)
                        .padding(.bottom, 24)

                    VStack(spacing: 16) {
                        AppTextField(
                            label: "Correo electrónico",
                            placeholder: "nombre@correo.com",
                            text: $email,
                            keyboard: .emailAddress,
                            contentType: .emailAddress,
                            error: errorDelCorreo
                        )
                        AppTextField(
                            label: "Contraseña",
                            placeholder: "Tu contraseña",
                            text: $password,
                            isSecure: true,
                            contentType: .password,
                            error: errorDeLaContraseña
                        )
                        SecondaryTextButton(title: "¿Olvidaste tu contraseña?", action: onOlvideLaContraseña)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.top, -12)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                PrimaryButton(title: "Iniciar sesión", action: iniciarSesion)
                SecondaryTextButton(title: "¿No tenés cuenta? Registrate", action: onIrARegistro)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(AppTheme.background)
        }
    }

    private func iniciarSesion() {
        errorDelCorreo = nil
        errorDeLaContraseña = nil
        if email.isEmpty { errorDelCorreo = "Completá este campo." }
        if password.isEmpty { errorDeLaContraseña = "Completá este campo." }
        guard errorDelCorreo == nil, errorDeLaContraseña == nil else { return }
        let service = AuthService(context: context)
        do {
            let atleta = try service.iniciarSesion(email: email, password: password)
            onLoginExitoso(atleta)
        } catch let error as AuthError {
            Self.ubicar(error, correo: &errorDelCorreo, contraseña: &errorDeLaContraseña)
        } catch {
            errorDeLaContraseña = error.localizedDescription
        }
    }

    /// No se dice cuál de los dos datos falló: así nadie puede averiguar qué correos tienen cuenta.
    static func ubicar(_ error: AuthError, correo: inout String?, contraseña: inout String?) {
        switch error {
        case .invalidEmail:
            correo = error.localizedDescription
        case .userNotFound, .wrongPassword:
            contraseña = "El correo o la contraseña no coinciden. Revisalos e intentá de nuevo."
        default:
            contraseña = error.localizedDescription
        }
    }
}

#Preview {
    LoginView(onLoginExitoso: { _ in }, onIrARegistro: {}, onOlvideLaContraseña: {})
        .environment(\.managedObjectContext, PersistenceController.shared.container.viewContext)
}
