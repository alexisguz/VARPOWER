import Testing
@testable import VARPOWER

struct LoginMensajesTests {
    @Test("Correo inexistente y contraseña errónea dan el mismo mensaje, bajo la contraseña")
    func credencialesNoDicenCualFallo() {
        var correo1: String?, clave1: String?
        var correo2: String?, clave2: String?
        LoginView.ubicar(.userNotFound, correo: &correo1, contraseña: &clave1)
        LoginView.ubicar(.wrongPassword, correo: &correo2, contraseña: &clave2)
        #expect(correo1 == nil && correo2 == nil)
        #expect(clave1 != nil)
        #expect(clave1 == clave2)
    }

    @Test("Un correo con formato inválido se marca en el campo del correo")
    func correoInvalido() {
        var correo: String?, clave: String?
        LoginView.ubicar(.invalidEmail, correo: &correo, contraseña: &clave)
        #expect(correo != nil)
        #expect(clave == nil)
    }
}
