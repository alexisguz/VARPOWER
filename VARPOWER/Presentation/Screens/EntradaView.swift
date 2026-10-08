import SwiftUI

struct EntradaView: View {
    let onComenzar: () -> Void

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 24) {
                Spacer()
                Image(systemName: "figure.strengthtraining.traditional")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 90, height: 90)
                    .foregroundColor(AppTheme.accent)

                VStack(spacing: 4) {
                    Text("Bienvenido a")
                        .foregroundColor(AppTheme.textPrimary)
                        .font(.title3)
                    Text("VARPOWER")
                        .font(.system(size: 40, weight: .heavy))
                        .foregroundColor(AppTheme.textPrimary)
                }
                Spacer()
                PrimaryButton(title: "Comenzar", action: onComenzar)
                    .padding(.horizontal, 32)
                    .padding(.bottom, 40)
            }
        }
    }
}

#Preview {
    EntradaView(onComenzar: {})
}
