import SwiftUI

/// Paleta basada en los mockups del TFG (Ilustraciones 4 a 8): fondo oscuro, acento rojo.
enum AppTheme {
    static let background = Color(red: 0.07, green: 0.07, blue: 0.07)
    static let cardBackground = Color(red: 0.14, green: 0.14, blue: 0.14)
    static let accent = Color(red: 0.91, green: 0.20, blue: 0.20)
    static let textPrimary = Color.white
    static let textSecondary = Color(white: 0.65)

    // Pantalla de resultado. Todos superan 4,5:1 de contraste sobre `cardBackground`.
    static let veredictoValido = Color(red: 0.365, green: 0.847, blue: 0.475)
    static let veredictoNulo = Color(red: 1.0, green: 0.478, blue: 0.478)
    static let veredictoIncompleto = Color(red: 1.0, green: 0.761, blue: 0.278)
    /// Rojo del botón principal: más oscuro que el acento para que el texto blanco se lea (5,5:1).
    static let botonPrincipal = Color(red: 0.788, green: 0.165, blue: 0.165)

    // Texto y campos. `accent` queda para bordes e iconos grandes (no llega a 4,5:1 como texto):
    // para escribir en rojo se usa `textoDeAcento` (6,8:1 sobre el fondo, 5,6:1 sobre las tarjetas).
    static let textoDeAcento = Color(red: 1.0, green: 0.42, blue: 0.42)
    /// Borde de los campos: 3,5:1 sobre el fondo, el mínimo para elementos que no son texto.
    static let bordeDeCampo = Color(white: 0.42)
    /// Texto de ayuda dentro de un campo vacío: 5,6:1 sobre `cardBackground`.
    static let textoDeAyuda = Color(white: 0.6)
}
