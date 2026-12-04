import SwiftUI
import CoreData

/// Registro del atleta en seis pasos: acceso, sexo, nacimiento, altura y peso, mejores levantamientos y
/// sobre vos. Los dos últimos se pueden omitir. La lógica vive en `ModeloDeRegistro`.
struct RegistroView: View {
    @Environment(\.managedObjectContext) private var context
    @State private var modelo = ModeloDeRegistro()

    let onRegistroExitoso: (Atleta) -> Void
    let onCancelar: () -> Void

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                encabezado
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        pasoActual
                        if let error = modelo.errorGeneral {
                            Label(error, systemImage: "exclamationmark.circle")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.textoDeAcento)
                        }
                    }
                    .padding(.top, 24)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .padding(.horizontal, 24)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: modelo.paso.esElUltimo ? "Finalizar" : "Continuar", action: continuar)
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .background(AppTheme.background)
        }
    }

    @ViewBuilder
    private var pasoActual: some View {
        switch modelo.paso {
        case .datos: PasoDatosDeAcceso(modelo: modelo)
        case .sexo: PasoSexo(modelo: modelo)
        case .nacimiento: PasoNacimiento(modelo: modelo)
        case .medidas: PasoAlturaYPeso(modelo: modelo)
        case .levantamientos: PasoMejoresLevantamientos(modelo: modelo)
        case .sobreMi: PasoSobreVos(modelo: modelo)
        }
    }

    // MARK: - Encabezado: volver, progreso, omitir

    private var encabezado: some View {
        HStack(spacing: 16) {
            Button(action: volver) {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(AppTheme.cardBackground, in: Circle())
            }
            .accessibilityLabel(modelo.paso == .datos ? "Volver al inicio de sesión" : "Paso anterior")

            BarraDeProgreso(paso: modelo.numeroDePaso, total: modelo.totalDePasos)

            if modelo.paso.esOmitible {
                Button("Omitir", action: omitir)
                    .font(.body.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)
                    .frame(width: 56, height: 44, alignment: .trailing)
            } else {
                // Mantiene el lugar para que la barra no cambie de largo entre pasos.
                Color.clear.frame(width: 56, height: 44)
            }
        }
        .padding(.top, 8)
    }

    // MARK: - Acciones

    private func volver() {
        if !modelo.retroceder() { onCancelar() }
    }

    private func continuar() {
        if let atleta = modelo.continuar(servicio: AuthService(context: context)) {
            onRegistroExitoso(atleta)
        }
    }

    private func omitir() {
        if let atleta = modelo.omitir(servicio: AuthService(context: context)) {
            onRegistroExitoso(atleta)
        }
    }
}

private struct BarraDeProgreso: View {
    let paso: Int
    let total: Int

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(AppTheme.cardBackground)
                Capsule()
                    .fill(AppTheme.accent)
                    .frame(width: geo.size.width * Double(paso) / Double(total))
                    .animation(.easeInOut(duration: 0.25), value: paso)
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityLabel("Progreso del registro")
        .accessibilityValue("Paso \(paso) de \(total)")
    }
}

#Preview {
    RegistroView(onRegistroExitoso: { _ in }, onCancelar: {})
        .environment(\.managedObjectContext, PersistenceController.shared.container.viewContext)
}
