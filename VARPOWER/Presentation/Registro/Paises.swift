import Foundation

struct Pais: Identifiable, Hashable {
    let codigo: String
    let nombre: String
    var id: String { codigo }

    var bandera: String {
        codigo.uppercased().unicodeScalars
            .compactMap { Unicode.Scalar(127397 + $0.value) }
            .map { String($0) }
            .joined()
    }

    static let todos: [Pais] = {
        let idioma = Locale(identifier: "es")
        return Locale.Region.isoRegions
            .map(\.identifier)
            .filter { $0.count == 2 }
            .compactMap { codigo in idioma.localizedString(forRegionCode: codigo).map { Pais(codigo: codigo, nombre: $0) } }
            .sorted { $0.nombre.localizedCompare($1.nombre) == .orderedAscending }
    }()

    static var predeterminado: String {
        let codigo = Locale.current.region?.identifier ?? "AR"
        return todos.contains { $0.codigo == codigo } ? codigo : "AR"
    }
}
