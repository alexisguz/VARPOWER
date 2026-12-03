import SwiftUI

/// Lo que hay que saber del video antes de analizarlo: qué levantamiento es y cuántos kilos se intentaron.
struct DatosDelLevantamientoView: View {
    let importando: Bool
    let onContinuar: (Double, TipoLevantamiento) -> Void
    let onCancelar: () -> Void

    @State private var texto = ""
    @State private var tipo: TipoLevantamiento?
    @State private var errorDelPeso: String?
    @State private var errorDelTipo: String?

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SecondaryTextButton(title: "Cancelar", action: onCancelar)
                    Spacer()
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("Datos del levantamiento")
                            .font(.title2.bold())
                            .foregroundStyle(AppTheme.textPrimary)
                            .accessibilityAddTraits(.isHeader)

                        AppTextField(
                            label: "Peso levantado (kg)",
                            placeholder: "80",
                            text: $texto,
                            keyboard: .decimalPad,
                            error: errorDelPeso
                        )

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Levantamiento")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(AppTheme.textPrimary)
                            ForEach(TipoLevantamiento.todos, id: \.self) { opcion in
                                OpcionDeLevantamiento(tipo: opcion, seleccionada: tipo == opcion) {
                                    tipo = opcion
                                    errorDelTipo = nil
                                }
                            }
                            if let errorDelTipo {
                                Label(errorDelTipo, systemImage: "exclamationmark.circle")
                                    .font(.subheadline)
                                    .foregroundStyle(AppTheme.textoDeAcento)
                            }
                        }
                    }
                    .padding(.top, 12)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .padding(.horizontal, 24)
        }
        .safeAreaInset(edge: .bottom) {
            Group {
                if importando {
                    ProgressView("Importando…")
                        .tint(AppTheme.accent)
                        .foregroundStyle(AppTheme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 50)
                } else {
                    PrimaryButton(title: "Continuar", action: continuar)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(AppTheme.background)
        }
        .interactiveDismissDisabled(importando)
        .onChange(of: texto) { _, _ in errorDelPeso = nil }
    }

    private func continuar() {
        errorDelPeso = nil
        errorDelTipo = nil
        let peso = PesoDelLevantamiento.interpretar(texto)
        if peso == nil {
            errorDelPeso = "Escribí los kilos, por ejemplo 80 o 62,5."
        }
        if tipo == nil {
            errorDelTipo = "Elegí el levantamiento."
        }
        guard let peso, let tipo else { return }
        onContinuar(peso, tipo)
    }
}

private struct OpcionDeLevantamiento: View {
    let tipo: TipoLevantamiento
    let seleccionada: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(tipo.nombre).font(.body)
                Spacer()
                if seleccionada {
                    Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
                }
            }
            .foregroundStyle(AppTheme.textPrimary)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(seleccionada ? AppTheme.botonPrincipal : AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(seleccionada ? AppTheme.accent : AppTheme.bordeDeCampo, lineWidth: seleccionada ? 2 : 1.5))
        }
        .accessibilityAddTraits(seleccionada ? .isSelected : [])
    }
}
