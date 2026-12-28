import LocalAuthentication

nonisolated enum BloqueoBiometrico {
    enum Resultado: Equatable {
        case autorizado
        case cancelado
    }

    static func autenticar(motivo: String) async -> Resultado {
        let contexto = LAContext()
        var error: NSError?
        guard contexto.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return .autorizado }
        do {
            let ok = try await contexto.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: motivo)
            return ok ? .autorizado : .cancelado
        } catch {
            return .cancelado
        }
    }
}
