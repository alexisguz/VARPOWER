import SwiftUI

struct EntradaView: View {
    let onComenzar: () -> Void

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 16) {
                Spacer()
                Text("Bienvenido a")
                    .font(.title3)
                    .foregroundStyle(AppTheme.textSecondary)
                MarcaVarpower(grande: true)
                Text("Precisión que levanta tu rendimiento.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(AppTheme.textSecondary)
                Spacer()
                PrimaryButton(title: "Comenzar", action: onComenzar)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 24)
        }
    }
}

#Preview {
    EntradaView(onComenzar: {})
}
