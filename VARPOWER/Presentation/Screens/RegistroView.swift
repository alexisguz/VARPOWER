import SwiftUI
import CoreData

struct RegistroView: View {
    @Environment(\.managedObjectContext) private var context

    @State private var step = 0

    // Datos del formulario (ver HU-001 y diagrama de clases: Atleta)
    @State private var nombre = ""
    @State private var apellido = ""
    @State private var email = ""
    @State private var password = ""
    @State private var esMujer = false
    @State private var edad: Double = 25
    @State private var peso: Double = 75
    @State private var errorMessage: String?

    let onRegistroExitoso: (Atleta) -> Void
    let onCancelar: () -> Void

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack {
                HStack {
                    Button(step == 0 ? "Cancelar" : "Atrás") {
                        if step == 0 { onCancelar() } else { step -= 1 }
                    }
                    .foregroundColor(AppTheme.accent)
                    Spacer()
                }
                .padding()

                Spacer()

                Group {
                    switch step {
                    case 0: pasoDatosPersonales
                    case 1: pasoSexo
                    case 2: pasoEdad
                    default: pasoPeso
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.red)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                }

                Spacer()
            }
            .padding(.horizontal, 24)
        }
    }

    // MARK: - Pasos (HU-001, criterios de aceptación)

    private var pasoDatosPersonales: some View {
        VStack(spacing: 16) {
            Text("Completa Tu Perfil")
                .font(.title2.bold())
                .foregroundColor(AppTheme.textPrimary)
            AppTextField(placeholder: "Nombre", text: $nombre)
            AppTextField(placeholder: "Apellido", text: $apellido)
            AppTextField(placeholder: "Email", text: $email, keyboard: .emailAddress)
            AppTextField(placeholder: "Contraseña", text: $password, isSecure: true)
            PrimaryButton(title: "Siguiente", action: validarPasoUno)
        }
    }

    private var pasoSexo: some View {
        VStack(spacing: 24) {
            Text("¿Cuál Es Tu Sexo?")
                .font(.title2.bold())
                .foregroundColor(AppTheme.textPrimary)
            HStack(spacing: 40) {
                SexoOptionButton(symbol: "♂", label: "Hombre", isSelected: !esMujer) { esMujer = false }
                SexoOptionButton(symbol: "♀", label: "Mujer", isSelected: esMujer) { esMujer = true }
            }
            PrimaryButton(title: "Siguiente") { step += 1 }
        }
    }

    private var pasoEdad: some View {
        VStack(spacing: 16) {
            Text("¿Cuál Es Tu Edad?")
                .font(.title2.bold())
                .foregroundColor(AppTheme.textPrimary)
            Text("\(Int(edad))")
                .font(.system(size: 48, weight: .bold))
                .foregroundColor(AppTheme.textPrimary)
            Slider(value: $edad, in: 14...80, step: 1)
                .tint(AppTheme.accent)
            PrimaryButton(title: "Siguiente") { step += 1 }
        }
    }

    private var pasoPeso: some View {
        VStack(spacing: 16) {
            Text("¿Cuál Es Tu Peso?")
                .font(.title2.bold())
                .foregroundColor(AppTheme.textPrimary)
            Text("\(Int(peso)) Kg")
                .font(.system(size: 48, weight: .bold))
                .foregroundColor(AppTheme.textPrimary)
            Slider(value: $peso, in: 30...250, step: 1)
                .tint(AppTheme.accent)
            PrimaryButton(title: "Finalizar", action: registrar)
        }
    }

    // MARK: - Lógica

    private func validarPasoUno() {
        errorMessage = nil
        guard !nombre.isEmpty, !apellido.isEmpty, !email.isEmpty, !password.isEmpty else {
            errorMessage = "Completá todos los campos."
            return
        }
        guard ValidationService.isValidEmail(email) else {
            errorMessage = "El correo no es válido."
            return
        }
        guard ValidationService.isValidPassword(password) else {
            errorMessage = "La contraseña debe tener 8+ caracteres, mayúscula, minúscula, número y símbolo."
            return
        }
        step += 1
    }

    private func registrar() {
        errorMessage = nil
        let service = AuthService(context: context)
        let fechaNacimiento = Calendar.current.date(byAdding: .year, value: -Int(edad), to: Date()) ?? Date()
        do {
            let atleta = try service.registrarAtleta(
                nombre: nombre,
                apellido: apellido,
                email: email,
                password: password,
                sexo: esMujer,
                fechaNacimiento: fechaNacimiento,
                peso: peso
            )
            onRegistroExitoso(atleta)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct SexoOptionButton: View {
    let symbol: String
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack {
                Text(symbol).font(.system(size: 40))
                Text(label).font(.footnote)
            }
            .frame(width: 100, height: 100)
            .background(isSelected ? AppTheme.accent : AppTheme.cardBackground)
            .foregroundColor(AppTheme.textPrimary)
            .clipShape(Circle())
        }
    }
}

#Preview {
    RegistroView(onRegistroExitoso: { _ in }, onCancelar: {})
        .environment(\.managedObjectContext, PersistenceController.shared.container.viewContext)
}
