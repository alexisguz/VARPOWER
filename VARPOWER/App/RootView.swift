import SwiftUI
import CoreData

enum AppScreen {
    case entrada
    case bloqueo
    case login
    case registro
    case recuperarContraseña
    case inicio
}

/// Controla la navegación entre las pantallas del Sprint 1.
/// A partir del Sprint 2 esto se puede migrar a NavigationStack si el flujo crece.
struct RootView: View {
    @Environment(\.managedObjectContext) private var context
    @State private var screen: AppScreen = SesionGuardada.hayUna ? .bloqueo : .entrada
    @State private var atletaActual: Atleta?

    var body: some View {
        switch screen {
        case .entrada:
            EntradaView(onComenzar: { screen = .login })

        case .bloqueo:
            BloqueoView(
                onAutorizado: {
                    if let atleta = SesionGuardada.atleta(en: context) {
                        atletaActual = atleta
                        screen = .inicio
                    } else {
                        SesionGuardada.olvidar()
                        screen = .login
                    }
                },
                onUsarOtraCuenta: {
                    SesionGuardada.olvidar()
                    screen = .login
                }
            )

        case .login:
            LoginView(
                onLoginExitoso: { atleta in
                    SesionGuardada.guardar(atleta)
                    atletaActual = atleta
                    screen = .inicio
                },
                onIrARegistro: { screen = .registro },
                onOlvideLaContraseña: { screen = .recuperarContraseña }
            )

        case .registro:
            RegistroView(
                onRegistroExitoso: { atleta in
                    SesionGuardada.guardar(atleta)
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
                    SesionGuardada.olvidar()
                    atletaActual = nil
                    screen = .login
                })
            }
        }
    }
}
