import SwiftUI

enum AppScreen {
    case entrada
    case login
    case registro
    case recuperarContraseña
    case inicio
}

/// Controla la navegación entre las pantallas del Sprint 1.
/// A partir del Sprint 2 esto se puede migrar a NavigationStack si el flujo crece.
struct RootView: View {
    @State private var screen: AppScreen = .entrada
    @State private var atletaActual: Atleta?

    var body: some View {
        switch screen {
        case .entrada:
            EntradaView(onComenzar: { screen = .login })

        case .login:
            LoginView(
                onLoginExitoso: { atleta in
                    atletaActual = atleta
                    screen = .inicio
                },
                onIrARegistro: { screen = .registro },
                onOlvideLaContraseña: { screen = .recuperarContraseña }
            )

        case .registro:
            RegistroView(
                onRegistroExitoso: { atleta in
                    atletaActual = atleta
                    screen = .inicio
                },
                onCancelar: { screen = .login }
            )

        case .recuperarContraseña:
            RecuperarContrasenaView(onVolver: { screen = .login })

        case .inicio:
            if let atleta = atletaActual {
                InicioView(atleta: atleta, onCerrarSesion: {
                    atletaActual = nil
                    screen = .login
                })
            }
        }
    }
}
