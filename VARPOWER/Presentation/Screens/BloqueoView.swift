import SwiftUI

/// Pantalla que aparece al abrir la app con la sesión guardada: pide Face ID y entra.
struct BloqueoView: View {
    let onAutorizado: () -> Void
    let onUsarOtraCuenta: () -> Void

    @State private var autenticando = false

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 24) {
                Spacer()
                MarcaVarpower()
                Image(systemName: "faceid")
                    .font(.system(size: 56))
                    .foregroundStyle(AppTheme.textPrimary)
                    .accessibilityHidden(true)
                Text("Entrá con Face ID")
                    .font(.title3.bold())
                    .foregroundStyle(AppTheme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                VStack(spacing: 8) {
                    PrimaryButton(title: "Desbloquear", icono: "faceid") { Task { await desbloquear() } }
                        .disabled(autenticando)
                    SecondaryTextButton(title: "Usar otra cuenta", action: onUsarOtraCuenta)
                }
            }
            .padding(24)
        }
        .task { await desbloquear() }
    }

    private func desbloquear() async {
        guard !autenticando else { return }
        autenticando = true
        defer { autenticando = false }
        if await BloqueoBiometrico.autenticar(motivo: "Entrá a tu cuenta de VARPOWER") == .autorizado {
            onAutorizado()
        }
    }
}
