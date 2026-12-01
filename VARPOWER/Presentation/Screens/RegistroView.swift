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
    @State private var errores: [Campo: String] = [:]
    @State private var errorGeneral: String?

    enum Campo { case nombre, apellido, email, password }

    private static let totalDePasos = 4

    let onRegistroExitoso: (Atleta) -> Void
    let onCancelar: () -> Void

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                encabezado
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        switch step {
                        case 0: pasoDatosPersonales
                        case 1: pasoSexo
                        case 2: pasoEdad
                        default: pasoPeso
                        }
                        if let errorGeneral {
                            Label(errorGeneral, systemImage: "exclamationmark.circle")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.textoDeAcento)
                        }
                    }
                    .padding(.top, 20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .padding(.horizontal, 24)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: step == Self.totalDePasos - 1 ? "Finalizar" : "Siguiente", action: avanzar)
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .background(AppTheme.background)
        }
    }

    // MARK: - Partes

    private var encabezado: some View {
        VStack(alignment: .leading, spacing: 8) {
            SecondaryTextButton(title: step == 0 ? "Cancelar" : "Atrás", icono: step == 0 ? nil : "chevron.left") {
                errores = [:]
                errorGeneral = nil
                if step == 0 { onCancelar() } else { step -= 1 }
            }
            Text("Paso \(step + 1) de \(Self.totalDePasos)")
                .font(.footnote)
                .foregroundStyle(AppTheme.textSecondary)
            ProgressView(value: Double(step + 1), total: Double(Self.totalDePasos))
                .tint(AppTheme.accent)
                .accessibilityHidden(true)
        }
    }

    private func titulo(_ texto: String) -> some View {
        Text(texto)
            .font(.title2.bold())
            .foregroundStyle(AppTheme.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Pasos (HU-001, criterios de aceptación)

    private var pasoDatosPersonales: some View {
        VStack(alignment: .leading, spacing: 16) {
            titulo("Completá tu perfil")
            AppTextField(label: "Nombre", placeholder: "Ana", text: $nombre, contentType: .givenName, error: errores[.nombre])
            AppTextField(label: "Apellido", placeholder: "Pérez", text: $apellido, contentType: .familyName, error: errores[.apellido])
            AppTextField(label: "Correo electrónico", placeholder: "nombre@correo.com", text: $email, keyboard: .emailAddress, contentType: .emailAddress, error: errores[.email])
            VStack(alignment: .leading, spacing: 6) {
                AppTextField(label: "Contraseña", placeholder: "Creá una contraseña", text: $password, isSecure: true, contentType: .newPassword, error: errores[.password])
                if errores[.password] == nil {
                    Text("Mínimo 8 caracteres, con mayúscula, minúscula, número y símbolo.")
                        .font(.footnote)
                        .foregroundStyle(AppTheme.textSecondary)
                }
            }
        }
    }

    private var pasoSexo: some View {
        VStack(alignment: .leading, spacing: 20) {
            titulo("¿Cuál es tu sexo?")
            HStack(spacing: 12) {
                OpcionDeSexo(simbolo: "figure.stand", etiqueta: "Hombre", seleccionada: !esMujer) { esMujer = false }
                OpcionDeSexo(simbolo: "figure.stand.dress", etiqueta: "Mujer", seleccionada: esMujer) { esMujer = true }
            }
        }
    }

    private var pasoEdad: some View {
        PasoConDeslizador(titulo: "¿Cuál es tu edad?", valor: "\(Int(edad)) años", etiqueta: "Edad", cantidad: $edad, rango: 14...80)
    }

    private var pasoPeso: some View {
        PasoConDeslizador(titulo: "¿Cuál es tu peso?", valor: "\(Int(peso)) kg", etiqueta: "Peso en kilos", cantidad: $peso, rango: 30...250)
    }

    // MARK: - Lógica

    private func avanzar() {
        errores = [:]
        errorGeneral = nil
        switch step {
        case 0: validarPasoUno()
        case Self.totalDePasos - 1: registrar()
        default: step += 1
        }
    }

    private func validarPasoUno() {
        var nuevos: [Campo: String] = [:]
        let vacio = "Completá este campo."
        if nombre.isEmpty { nuevos[.nombre] = vacio }
        if apellido.isEmpty { nuevos[.apellido] = vacio }
        if email.isEmpty {
            nuevos[.email] = vacio
        } else if !ValidationService.isValidEmail(email) {
            nuevos[.email] = "El correo no es válido."
        }
        if password.isEmpty {
            nuevos[.password] = vacio
        } else if !ValidationService.isValidPassword(password) {
            nuevos[.password] = "La contraseña debe tener 8 o más caracteres, mayúscula, minúscula, número y símbolo."
        }
        errores = nuevos
        if nuevos.isEmpty { step += 1 }
    }

    private func registrar() {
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
        } catch AuthError.emailAlreadyRegistered {
            // El problema está en el primer paso: se vuelve ahí para corregirlo.
            step = 0
            errores = [.email: AuthError.emailAlreadyRegistered.localizedDescription]
        } catch {
            errorGeneral = error.localizedDescription
        }
    }
}

private struct OpcionDeSexo: View {
    let simbolo: String
    let etiqueta: String
    let seleccionada: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: simbolo).font(.largeTitle).accessibilityHidden(true)
                HStack(spacing: 4) {
                    if seleccionada { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                    Text(etiqueta).font(.headline)
                }
            }
            .foregroundStyle(AppTheme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 120)
            .background(seleccionada ? AppTheme.botonPrincipal : AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(seleccionada ? AppTheme.accent : AppTheme.bordeDeCampo, lineWidth: seleccionada ? 2 : 1.5))
        }
        .accessibilityAddTraits(seleccionada ? .isSelected : [])
    }
}

private struct PasoConDeslizador: View {
    let titulo: String
    let valor: String
    let etiqueta: String
    @Binding var cantidad: Double
    let rango: ClosedRange<Double>

    @ScaledMetric(relativeTo: .largeTitle) private var tamañoDelNumero: CGFloat = 48

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(titulo)
                .font(.title2.bold())
                .foregroundStyle(AppTheme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(valor)
                .font(.system(size: tamañoDelNumero, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(AppTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            Slider(value: $cantidad, in: rango, step: 1)
                .tint(AppTheme.accent)
                .frame(minHeight: 44)
                .accessibilityLabel(etiqueta)
                .accessibilityValue(valor)
        }
    }
}

#Preview {
    RegistroView(onRegistroExitoso: { _ in }, onCancelar: {})
        .environment(\.managedObjectContext, PersistenceController.shared.container.viewContext)
}
