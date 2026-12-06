import LocalAuthentication

/// Pide Face ID (o Touch ID) para entrar. Si el dispositivo no tiene ni biometría ni código, deja pasar.
nonisolated enum BloqueoBiometrico {
    enum Resultado: Equatable {
        case autorizado
        case cancelado
    }

    static func autenticar(motivo: String) async -> Resultado {
        let contexto = LAContext()
        var error: NSError?
        // Con código de respaldo si Face ID falla.
        guard contexto.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return .autorizado }
        do {
            let ok = try await contexto.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: motivo)
            return ok ? .autorizado : .cancelado
        } catch {
            return .cancelado
        }
    }
}
