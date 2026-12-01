import SwiftUI

/// El símbolo de pesas con el nombre de la app.
struct MarcaVarpower: View {
    var grande = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "dumbbell.fill")
                .font(grande ? .system(size: 56) : .title2)
                .foregroundStyle(AppTheme.textoDeAcento)
                .accessibilityHidden(true)
            Text("VARPOWER")
                .font(grande ? .largeTitle.weight(.heavy) : .subheadline.weight(.semibold))
                .tracking(grande ? 1 : 1.5)
                .foregroundStyle(AppTheme.textPrimary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("VARPOWER")
    }
}
