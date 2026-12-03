import SwiftUI

/// Corregir (o agregar) los kilos de un video que ya está en la lista.
struct EditarPesoView: View {
    let pesoActual: Double?
    let onGuardar: (Double) -> Void
    let onCancelar: () -> Void

    @State private var texto: String
    @State private var error: String?

    init(pesoActual: Double?, onGuardar: @escaping (Double) -> Void, onCancelar: @escaping () -> Void) {
        self.pesoActual = pesoActual
        self.onGuardar = onGuardar
        self.onCancelar = onCancelar
        _texto = State(initialValue: pesoActual.map(PesoDelLevantamiento.textoEditable) ?? "")
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    SecondaryTextButton(title: "Cancelar", action: onCancelar)
                    Spacer()
                }
                Text(pesoActual == nil ? "Agregar el peso" : "Editar el peso")
                    .font(.title2.bold())
                    .foregroundStyle(AppTheme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                AppTextField(
                    label: "Peso levantado (kg)",
                    placeholder: "80",
                    text: $texto,
                    keyboard: .decimalPad,
                    error: error
                )
                Spacer()
            }
            .padding(.horizontal, 24)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Guardar", action: guardar)
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .background(AppTheme.background)
        }
        .onChange(of: texto) { _, _ in error = nil }
    }

    private func guardar() {
        guard let peso = PesoDelLevantamiento.interpretar(texto) else {
            error = "Escribí los kilos, por ejemplo 80 o 62,5."
            return
        }
        onGuardar(peso)
    }
}
