import CoreData
import Foundation
import Testing
@testable import VARPOWER

/// Registro en seis pasos: validación de cada paso, correo repetido, contraseña en vivo, unidades y perfil opcional.
@MainActor
@Suite("Tests del registro", .serialized)
struct RegistroTests {

    let context: NSManagedObjectContext
    let servicio: AuthService

    init() {
        context = PersistenceController(inMemory: true).container.viewContext
        servicio = AuthService(context: context)
    }

    private func modeloEnPasoDeDatos() -> ModeloDeRegistro {
        let m = ModeloDeRegistro()
        m.nombre = "ana"
        m.apellido = "pérez"
        m.email = "ana@correo.com"
        m.password = "Clave#1234"
        return m
    }

    /// Lleva un modelo hasta el paso de mejores levantamientos con todo lo anterior bien cargado.
    private func modeloEnLevantamientos() -> ModeloDeRegistro {
        let m = modeloEnPasoDeDatos()
        m.continuar(servicio: servicio)   // datos
        m.continuar(servicio: servicio)   // sexo
        m.continuar(servicio: servicio)   // nacimiento
        m.pesoTexto = "70"
        m.continuar(servicio: servicio)   // medidas
        return m
    }

    // MARK: - Paso 1

    @Test("El nombre y el apellido se guardan con la primera letra en mayúscula")
    func mayusculaInicial() throws {
        #expect(ValidationService.conInicialEnMayuscula("  ana ") == "Ana")
        #expect(ValidationService.conInicialEnMayuscula("de la Cruz") == "De la Cruz")
        #expect(ValidationService.conInicialEnMayuscula("McDonald") == "McDonald")
        let atleta = try servicio.registrarAtleta(nombre: "ana", apellido: "pérez", email: "a@b.com", password: "Clave#1234",
                                                 sexo: true, fechaNacimiento: Date(), peso: 60)
        #expect(atleta.nombre == "Ana")
        #expect(atleta.apellido == "Pérez")
    }

    @Test("Al terminar el primer paso se verifica que el correo no esté registrado")
    func correoRepetidoEnElPrimerPaso() throws {
        try servicio.registrarAtleta(nombre: "Luz", apellido: "Gómez", email: "ana@correo.com", password: "Clave#1234",
                                     sexo: true, fechaNacimiento: Date(), peso: 60)
        let m = modeloEnPasoDeDatos()
        m.email = "ANA@correo.com"   // distinto en mayúsculas: sigue siendo el mismo correo
        #expect(m.continuar(servicio: servicio) == nil)
        #expect(m.paso == .datos)
        #expect(m.error(de: .email) == "Ese correo ya está registrado.")
        // Al corregirlo, el error se va y se puede seguir.
        m.email = "otra@correo.com"
        m.revisarCampo(.email)
        #expect(m.error(de: .email) == nil)
        m.continuar(servicio: servicio)
        #expect(m.paso == .sexo)
    }

    @Test("Los campos vacíos y los datos inválidos bloquean el primer paso")
    func primerPasoInvalido() {
        let m = ModeloDeRegistro()
        m.continuar(servicio: servicio)
        #expect(m.paso == .datos)
        #expect(m.error(de: .nombre) != nil)
        #expect(m.error(de: .apellido) != nil)
        #expect(m.error(de: .email) != nil)
        #expect(m.error(de: .password) != nil)
    }

    @Test("La contraseña deja de marcarse en rojo apenas cumple los requisitos")
    func contraseñaEnVivo() {
        let m = modeloEnPasoDeDatos()
        m.password = "abc"
        m.continuar(servicio: servicio)
        #expect(m.error(de: .password) != nil)
        m.password = "Abcdefg1"   // todavía sin símbolo
        m.revisarCampo(.password)
        #expect(m.error(de: .password) != nil)
        m.password = "Abcdefg1!"
        m.revisarCampo(.password)
        #expect(m.error(de: .password) == nil)
        #expect(m.requisitosDeContraseña.allSatisfy { $0.cumplido })
    }

    // MARK: - Pasos 3 y 4

    @Test("No se puede registrar a un menor de 14 años")
    func edadMinima() {
        let m = modeloEnPasoDeDatos()
        m.continuar(servicio: servicio)
        m.continuar(servicio: servicio)
        #expect(m.paso == .nacimiento)
        m.fechaDeNacimiento = Calendar.current.date(byAdding: .year, value: -10, to: Date())!
        m.continuar(servicio: servicio)
        #expect(m.paso == .nacimiento)
        #expect(m.errorGeneral != nil)
        m.fechaDeNacimiento = Calendar.current.date(byAdding: .year, value: -20, to: Date())!
        m.continuar(servicio: servicio)
        #expect(m.paso == .medidas)
        #expect(m.edad == 20)
    }

    @Test("Conversiones de altura y peso")
    func conversiones() {
        #expect(abs(Medidas.kilos(desde: 220.462, en: .libras) - 100) < 0.01)
        #expect(abs(Medidas.valor(desdeKilos: 100, en: .libras) - 220.462) < 0.01)
        #expect(abs(Medidas.centimetros(pies: 5, pulgadas: 9) - 175.26) < 0.01)
        let (pies, pulgadas) = Medidas.piesYPulgadas(centimetros: 175)
        #expect(pies == 5 && pulgadas == 9)
        let casi = Medidas.piesYPulgadas(centimetros: 182.8)   // 71,97 pulgadas → 6 pies 0 pulgadas
        #expect(casi.pies == 6 && casi.pulgadas == 0)
        #expect(Medidas.numero(de: "72,5") == 72.5)
        #expect(Medidas.numero(de: "abc") == nil)
        #expect(Medidas.texto(de: 72.0) == "72")
        #expect(Medidas.texto(de: 72.46) == "72,5")
    }

    @Test("El peso corporal tiene que estar en el rango, también en libras")
    func rangoDePeso() {
        let m = modeloEnPasoDeDatos()
        for _ in 0..<3 { m.continuar(servicio: servicio) }
        #expect(m.paso == .medidas)
        m.pesoTexto = ""
        m.continuar(servicio: servicio)
        #expect(m.error(de: .peso) != nil)
        m.pesoTexto = "20"
        m.continuar(servicio: servicio)
        #expect(m.error(de: .peso) != nil)
        m.cambiarUnidadDePeso(a: .libras)   // 20 kg → 44,1 lb: sigue fuera de rango
        #expect(m.pesoTexto == "44,1")
        m.continuar(servicio: servicio)
        #expect(m.error(de: .peso) != nil)
        m.pesoTexto = "154"
        m.continuar(servicio: servicio)
        #expect(m.paso == .levantamientos)
        #expect(abs((m.pesoCorporalKg ?? 0) - 69.85) < 0.05)
    }

    @Test("Cambiar la unidad de altura mantiene la altura")
    func cambioDeUnidadDeAltura() {
        let m = ModeloDeRegistro()
        m.alturaEnCm = 175
        m.cambiarUnidadDeAltura(a: .piesYPulgadas)
        #expect(m.pies == 5 && m.pulgadas == 9)
        m.cambiarUnidadDeAltura(a: .centimetros)
        #expect(m.alturaEnCm == 175)
    }

    // MARK: - Pasos opcionales

    @Test("Omitir los mejores levantamientos no guarda nada de ese paso")
    func omitirLevantamientos() {
        let m = modeloEnLevantamientos()
        #expect(m.paso == .levantamientos)
        m.sentadillaTexto = "180"
        m.omitir(servicio: servicio)
        #expect(m.paso == .sobreMi)
        #expect(m.sentadillaTexto.isEmpty)
        #expect(m.perfil.mejorSentadillaKg == nil)
    }

    @Test("Los levantamientos son opcionales pero, si se escriben, tienen que ser pesos posibles")
    func validarLevantamientos() {
        let m = modeloEnLevantamientos()
        m.sentadillaTexto = "abc"
        m.continuar(servicio: servicio)
        #expect(m.paso == .levantamientos)
        #expect(m.error(de: .sentadilla) != nil)
        m.sentadillaTexto = "180"
        m.pesoMuertoTexto = "9999"
        m.continuar(servicio: servicio)
        #expect(m.error(de: .pesoMuerto) != nil)
        m.pesoMuertoTexto = "212"
        m.continuar(servicio: servicio)   // press de banca vacío está bien
        #expect(m.paso == .sobreMi)
        #expect(m.perfil.mejorSentadillaKg == 180)
        #expect(m.perfil.mejorPesoMuertoKg == 212)
        #expect(m.perfil.mejorBancaKg == nil)
    }

    @Test("Los levantamientos en libras se guardan en kilos")
    func levantamientosEnLibras() {
        let m = modeloEnLevantamientos()
        m.cambiarUnidadDePeso(a: .libras)
        m.bancaTexto = "220,5"
        m.continuar(servicio: servicio)
        #expect(abs((m.perfil.mejorBancaKg ?? 0) - 100) < 0.05)
        #expect(m.perfil.usaLibras)
    }

    @Test("Nombre de usuario: requisitos y unicidad")
    func nombreDeUsuario() throws {
        #expect(ValidationService.isValidUsername("ana_92"))
        #expect(!ValidationService.isValidUsername("al"))
        #expect(!ValidationService.isValidUsername("ana pérez"))
        #expect(!ValidationService.isValidUsername(String(repeating: "a", count: 31)))
        try servicio.registrarAtleta(nombre: "Luz", apellido: "Gómez", email: "luz@correo.com", password: "Clave#1234",
                                     sexo: true, fechaNacimiento: Date(), peso: 60, perfil: PerfilDelAtleta(usuario: "luz_g"))
        let m = modeloEnLevantamientos()
        m.omitir(servicio: servicio)
        #expect(m.paso == .sobreMi)
        m.usuario = "LUZ_G"
        m.continuar(servicio: servicio)
        #expect(m.error(de: .usuario) == "Ese nombre de usuario ya está en uso.")
        m.usuario = ""
        m.continuar(servicio: servicio)
        #expect(m.error(de: .usuario) != nil)
    }

    // MARK: - Cuenta completa

    @Test("Registro completo con el perfil opcional")
    func registroCompleto() throws {
        let m = modeloEnLevantamientos()
        m.sentadillaTexto = "180"
        m.continuar(servicio: servicio)
        m.usuario = "ana_p"
        m.bio = "Powerlifter"
        m.nacionalidad = "AR"
        let atleta = try #require(m.continuar(servicio: servicio))
        #expect(atleta.nombre == "Ana" && atleta.apellido == "Pérez")
        #expect(atleta.usuario == "ana_p")
        #expect(atleta.bio == "Powerlifter")
        #expect(atleta.nacionalidad == "AR")
        #expect(atleta.mejorSentadilla == 180)
        #expect(atleta.alturaEnCm == 175)
        #expect(atleta.peso == 70)
        #expect(atleta.usaLibras == false)
    }

    @Test("Omitiendo los dos pasos opcionales la cuenta queda sin esos datos")
    func registroSinPerfilOpcional() throws {
        let m = modeloEnLevantamientos()
        m.omitir(servicio: servicio)
        let atleta = try #require(m.omitir(servicio: servicio))
        #expect(atleta.usuario == nil)
        #expect(atleta.bio == nil)
        #expect(atleta.nacionalidad == nil)
        #expect(atleta.mejorSentadilla == nil && atleta.mejorPesoMuerto == nil && atleta.mejorBanca == nil)
        #expect(atleta.alturaEnCm == 175)
    }

    @Test("Volver atrás limpia los errores y desde el primer paso avisa que hay que salir")
    func retroceder() {
        let m = modeloEnPasoDeDatos()
        m.continuar(servicio: servicio)
        #expect(m.paso == .sexo)
        #expect(m.retroceder())
        #expect(m.paso == .datos)
        #expect(!m.retroceder())
    }

    @Test("La nacionalidad por defecto es un país de la lista")
    func paisPredeterminado() {
        #expect(Pais.todos.contains { $0.codigo == Pais.predeterminado })
        #expect(Pais(codigo: "AR", nombre: "Argentina").bandera == "🇦🇷")
    }
}

@MainActor
@Suite("Disponibilidad del nombre de usuario", .serialized)
struct DisponibilidadDeUsuarioTests {
    @Test("Avisa si el usuario está libre, ocupado o todavía no se puede comprobar")
    func disponibilidad() async throws {
        let context = PersistenceController(inMemory: true).container.viewContext
        let servicio = AuthService(context: context)
        try servicio.registrarAtleta(nombre: "Luz", apellido: "Gómez", email: "luz@correo.com", password: "Clave#1234",
                                     sexo: true, fechaNacimiento: Date(), peso: 60, perfil: PerfilDelAtleta(usuario: "luz_g"))
        let m = ModeloDeRegistro()
        m.usuario = "al"   // no cumple los requisitos: no se consulta
        await m.comprobarUsuario(servicio: servicio)
        #expect(m.disponibilidadDeUsuario == .sinComprobar)
        m.usuario = "LUZ_G"
        await m.comprobarUsuario(servicio: servicio)
        #expect(m.disponibilidadDeUsuario == .ocupado)
        m.usuario = "luz_nueva"
        await m.comprobarUsuario(servicio: servicio)
        #expect(m.disponibilidadDeUsuario == .disponible)
    }
}
