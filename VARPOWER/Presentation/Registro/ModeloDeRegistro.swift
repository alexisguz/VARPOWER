import Foundation
import Observation

/// El estado y las reglas del registro, sin nada de SwiftUI: qué pasos hay, qué se valida en cada uno
/// y qué se guarda al final. Los pasos "Mejores levantamientos" y "Sobre vos" se pueden omitir.
@MainActor
@Observable
final class ModeloDeRegistro {
    enum Paso: Int, CaseIterable {
        case datos, sexo, nacimiento, medidas, levantamientos, sobreMi

        var esOmitible: Bool { self == .levantamientos || self == .sobreMi }
        var esElUltimo: Bool { self == Paso.allCases.last }
    }

    enum Campo: Hashable {
        case nombre, apellido, email, password, peso
        case sentadilla, pesoMuerto, banca
        case usuario
    }

    static let largoMaximoDeBio = 160

    private(set) var paso: Paso = .datos
    private(set) var errores: [Campo: String] = [:]
    var errorGeneral: String?

    // Paso 1: datos de acceso
    var nombre = ""
    var apellido = ""
    var email = ""
    var password = ""

    // Paso 2
    var esMujer = false

    // Paso 3
    var fechaDeNacimiento: Date = Calendar.current.date(byAdding: .year, value: -25, to: Date()) ?? Date()

    // Paso 4
    private(set) var unidadDePeso: UnidadDePeso = .kilos
    private(set) var unidadDeAltura: UnidadDeAltura = .centimetros
    var alturaEnCm = 175
    var pies = 5
    var pulgadas = 9
    var pesoTexto = ""

    // Paso 5
    var sentadillaTexto = ""
    var pesoMuertoTexto = ""
    var bancaTexto = ""
    private(set) var omitioLevantamientos = false

    // Paso 6
    var usuario = ""
    var bio = ""
    var nacionalidad = Pais.predeterminado
    private(set) var omitioSobreMi = false

    // MARK: - Lectura

    var numeroDePaso: Int { paso.rawValue + 1 }
    var totalDePasos: Int { Paso.allCases.count }
    var edad: Int { Medidas.edad(nacido: fechaDeNacimiento) }

    /// Los nacidos después de esta fecha son menores de la edad mínima.
    var fechaMaximaDeNacimiento: Date {
        Calendar.current.date(byAdding: .year, value: -Medidas.edadMinima, to: Date()) ?? Date()
    }

    var requisitosDeContraseña: [ValidationService.Requisito] { ValidationService.requisitosDeContraseña(password) }
    var requisitosDeUsuario: [ValidationService.Requisito] { ValidationService.requisitosDeUsuario(usuario) }

    func error(de campo: Campo) -> String? { errores[campo] }

    // MARK: - Disponibilidad del nombre de usuario

    enum DisponibilidadDeUsuario: Equatable {
        /// Todavía no hay nada que comprobar (vacío o con requisitos sin cumplir).
        case sinComprobar
        case comprobando
        case disponible
        case ocupado
    }

    private(set) var disponibilidadDeUsuario: DisponibilidadDeUsuario = .sinComprobar

    /// Mira si el nombre de usuario escrito está libre. Se llama cada vez que cambia; si cambia de nuevo mientras
    /// espera, la tarea se cancela y no pisa el resultado nuevo.
    func comprobarUsuario(servicio: AuthService) async {
        let nombre = usuario.trimmingCharacters(in: .whitespaces)
        guard ValidationService.isValidUsername(nombre) else {
            disponibilidadDeUsuario = .sinComprobar
            return
        }
        disponibilidadDeUsuario = .comprobando
        // Pequeña espera para no consultar con cada letra que se escribe.
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        let ocupado = (try? servicio.usuarioYaRegistrado(nombre)) ?? false
        guard !Task.isCancelled else { return }
        disponibilidadDeUsuario = ocupado ? .ocupado : .disponible
    }

    // MARK: - Navegación

    /// Vuelve un paso. Devuelve false si ya estaba en el primero (hay que salir del registro).
    func retroceder() -> Bool {
        errores = [:]
        errorGeneral = nil
        guard let anterior = Paso(rawValue: paso.rawValue - 1) else { return false }
        paso = anterior
        return true
    }

    /// Valida el paso actual y pasa al siguiente. En el último paso crea la cuenta y devuelve el atleta.
    @discardableResult
    func continuar(servicio: AuthService) -> Atleta? {
        errores = [:]
        errorGeneral = nil
        guard validarPasoActual(servicio: servicio) else { return nil }
        if paso == .datos {
            nombre = ValidationService.conInicialEnMayuscula(nombre)
            apellido = ValidationService.conInicialEnMayuscula(apellido)
            email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if paso == .levantamientos { omitioLevantamientos = false }
        if paso == .sobreMi { omitioSobreMi = false }
        return seguirOCrearCuenta(servicio: servicio)
    }

    /// Salta el paso opcional actual sin guardar lo que se haya escrito en él.
    @discardableResult
    func omitir(servicio: AuthService) -> Atleta? {
        guard paso.esOmitible else { return nil }
        errores = [:]
        errorGeneral = nil
        switch paso {
        case .levantamientos:
            sentadillaTexto = ""
            pesoMuertoTexto = ""
            bancaTexto = ""
            omitioLevantamientos = true
        case .sobreMi:
            usuario = ""
            bio = ""
            omitioSobreMi = true
        default:
            break
        }
        return seguirOCrearCuenta(servicio: servicio)
    }

    private func seguirOCrearCuenta(servicio: AuthService) -> Atleta? {
        if let siguiente = Paso(rawValue: paso.rawValue + 1) {
            paso = siguiente
            return nil
        }
        return crearCuenta(servicio: servicio)
    }

    // MARK: - Cambios mientras se escribe

    /// Saca el error de un campo en cuanto lo que hay escrito ya lo resuelve (la contraseña, apenas cumple todo).
    func revisarCampo(_ campo: Campo) {
        guard errores[campo] != nil else { return }
        // Si sigue mal, el mensaje se actualiza a lo que falta ahora (no queda uno viejo).
        errores[campo] = mensajeDeError(de: campo)
    }

    func limitarBio() {
        if bio.count > Self.largoMaximoDeBio { bio = String(bio.prefix(Self.largoMaximoDeBio)) }
    }

    /// Cambia la unidad y convierte lo que ya se escribió, para que el valor siga siendo el mismo.
    func cambiarUnidadDePeso(a nueva: UnidadDePeso) {
        guard nueva != unidadDePeso else { return }
        let anterior = unidadDePeso
        func convertir(_ texto: String) -> String {
            guard let valor = Medidas.numero(de: texto) else { return texto }
            let enKilos = Medidas.kilos(desde: valor, en: anterior)
            return Medidas.texto(de: Medidas.valor(desdeKilos: enKilos, en: nueva))
        }
        pesoTexto = convertir(pesoTexto)
        sentadillaTexto = convertir(sentadillaTexto)
        pesoMuertoTexto = convertir(pesoMuertoTexto)
        bancaTexto = convertir(bancaTexto)
        unidadDePeso = nueva
        for campo in [Campo.peso, .sentadilla, .pesoMuerto, .banca] { revisarCampo(campo) }
    }

    /// Cambia entre centímetros y pies y pulgadas sin perder la altura elegida.
    func cambiarUnidadDeAltura(a nueva: UnidadDeAltura) {
        guard nueva != unidadDeAltura else { return }
        switch nueva {
        case .piesYPulgadas:
            let convertido = Medidas.piesYPulgadas(centimetros: Double(alturaEnCm))
            pies = min(max(convertido.pies, 3), 8)
            pulgadas = convertido.pulgadas
        case .centimetros:
            let cm = Int(Medidas.centimetros(pies: pies, pulgadas: pulgadas).rounded())
            alturaEnCm = min(max(cm, Medidas.rangoDeAlturaCm.lowerBound), Medidas.rangoDeAlturaCm.upperBound)
        }
        unidadDeAltura = nueva
    }

    // MARK: - Valores finales

    var alturaFinalCm: Double {
        switch unidadDeAltura {
        case .centimetros: Double(alturaEnCm)
        case .piesYPulgadas: Medidas.centimetros(pies: pies, pulgadas: pulgadas)
        }
    }

    var pesoCorporalKg: Double? {
        Medidas.numero(de: pesoTexto).map { Medidas.kilos(desde: $0, en: unidadDePeso) }
    }

    /// Texto de ayuda con el rango habitual en las dos unidades.
    var ayudaDelRangoDePeso: String {
        let r = Medidas.rangoDePesoCorporalKg
        return "Rango habitual: \(Int(r.lowerBound))–\(Int(r.upperBound)) kg (\(Int((r.lowerBound * Medidas.librasPorKilo).rounded()))–\(Int((r.upperBound * Medidas.librasPorKilo).rounded())) lb)"
    }

    // MARK: - Validación

    private func validarPasoActual(servicio: AuthService) -> Bool {
        var nuevos: [Campo: String] = [:]
        switch paso {
        case .datos:
            for campo in [Campo.nombre, .apellido, .email, .password] {
                if let mensaje = mensajeDeError(de: campo) { nuevos[campo] = mensaje }
            }
            // Recién con todo bien escrito se mira si el correo ya tiene cuenta.
            if nuevos.isEmpty, (try? servicio.correoYaRegistrado(email)) == true {
                nuevos[.email] = AuthError.emailAlreadyRegistered.localizedDescription
            }
        case .sexo:
            break
        case .nacimiento:
            if edad < Medidas.edadMinima {
                errorGeneral = "Tenés que tener al menos \(Medidas.edadMinima) años para registrarte."
                return false
            }
        case .medidas:
            if let mensaje = mensajeDeError(de: .peso) { nuevos[.peso] = mensaje }
        case .levantamientos:
            for campo in [Campo.sentadilla, .pesoMuerto, .banca] {
                if let mensaje = mensajeDeError(de: campo) { nuevos[campo] = mensaje }
            }
        case .sobreMi:
            if let mensaje = mensajeDeError(de: .usuario) {
                nuevos[.usuario] = mensaje
            } else if (try? servicio.usuarioYaRegistrado(usuario)) == true {
                nuevos[.usuario] = AuthError.usernameAlreadyTaken.localizedDescription
            }
        }
        errores = nuevos
        return nuevos.isEmpty && errorGeneral == nil
    }

    /// El mensaje que corresponde hoy a un campo, o nil si está bien. No mira la base de datos.
    private func mensajeDeError(de campo: Campo) -> String? {
        let vacio = "Completá este campo."
        switch campo {
        case .nombre:
            return ValidationService.conInicialEnMayuscula(nombre).isEmpty ? vacio : nil
        case .apellido:
            return ValidationService.conInicialEnMayuscula(apellido).isEmpty ? vacio : nil
        case .email:
            let correo = email.trimmingCharacters(in: .whitespacesAndNewlines)
            if correo.isEmpty { return vacio }
            return ValidationService.isValidEmail(correo) ? nil : "El correo no es válido."
        case .password:
            if password.isEmpty { return vacio }
            return ValidationService.isValidPassword(password) ? nil : "La contraseña todavía no cumple los requisitos."
        case .peso:
            guard let valor = Medidas.numero(de: pesoTexto) else { return "Escribí tu peso con números." }
            let kilos = Medidas.kilos(desde: valor, en: unidadDePeso)
            return Medidas.rangoDePesoCorporalKg.contains(kilos) ? nil : "Escribí un peso dentro del rango habitual."
        case .sentadilla: return mensajeDeLevantamiento(sentadillaTexto)
        case .pesoMuerto: return mensajeDeLevantamiento(pesoMuertoTexto)
        case .banca: return mensajeDeLevantamiento(bancaTexto)
        case .usuario:
            let nombre = usuario.trimmingCharacters(in: .whitespaces)
            if nombre.isEmpty { return "Elegí un nombre de usuario o tocá Omitir." }
            return ValidationService.isValidUsername(nombre) ? nil : "El nombre de usuario no cumple los requisitos."
        }
    }

    /// Un levantamiento vacío está bien (es opcional); si hay algo escrito tiene que ser un peso posible.
    private func mensajeDeLevantamiento(_ texto: String) -> String? {
        if texto.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
        guard let valor = Medidas.numero(de: texto) else { return "Escribí el peso con números." }
        let kilos = Medidas.kilos(desde: valor, en: unidadDePeso)
        return Medidas.rangoDeLevantamientoKg.contains(kilos) ? nil : "Escribí un peso posible."
    }

    // MARK: - Crear la cuenta

    private func levantamientoEnKilos(_ texto: String) -> Double? {
        Medidas.numero(de: texto).map { Medidas.kilos(desde: $0, en: unidadDePeso) }
    }

    var perfil: PerfilDelAtleta {
        var perfil = PerfilDelAtleta(alturaCm: alturaFinalCm, usaLibras: unidadDePeso == .libras)
        if !omitioLevantamientos {
            perfil.mejorSentadillaKg = levantamientoEnKilos(sentadillaTexto)
            perfil.mejorPesoMuertoKg = levantamientoEnKilos(pesoMuertoTexto)
            perfil.mejorBancaKg = levantamientoEnKilos(bancaTexto)
        }
        if !omitioSobreMi {
            perfil.usuario = usuario.trimmingCharacters(in: .whitespaces)
            perfil.bio = bio
            perfil.nacionalidad = nacionalidad
        }
        return perfil
    }

    private func crearCuenta(servicio: AuthService) -> Atleta? {
        do {
            return try servicio.registrarAtleta(
                nombre: nombre,
                apellido: apellido,
                email: email,
                password: password,
                sexo: esMujer,
                fechaNacimiento: fechaDeNacimiento,
                peso: pesoCorporalKg ?? 0,
                perfil: perfil
            )
        } catch AuthError.emailAlreadyRegistered {
            // Alguien pudo registrarse con ese correo mientras tanto: se vuelve al primer paso.
            paso = .datos
            errores = [.email: AuthError.emailAlreadyRegistered.localizedDescription]
        } catch AuthError.usernameAlreadyTaken {
            errores = [.usuario: AuthError.usernameAlreadyTaken.localizedDescription]
        } catch {
            errorGeneral = error.localizedDescription
        }
        return nil
    }
}
