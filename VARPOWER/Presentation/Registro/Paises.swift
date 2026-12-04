import Foundation

struct Pais: Identifiable, Hashable {
    /// Código ISO 3166-1 alfa-2 ("AR").
    let codigo: String
    let nombre: String
    var id: String { codigo }

    /// La bandera sale de las letras del código (cada una pasa a su símbolo regional).
    var bandera: String {
        codigo.uppercased().unicodeScalars
            .compactMap { Unicode.Scalar(127397 + $0.value) }
            .map { String($0) }
            .joined()
    }

    /// Países y territorios con su nombre en español, ordenados alfabéticamente.
    static let todos: [Pais] = {
        let idioma = Locale(identifier: "es")
        return Locale.Region.isoRegions
            .map(\.identifier)
            .filter { $0.count == 2 }
            .compactMap { codigo in idioma.localizedString(forRegionCode: codigo).map { Pais(codigo: codigo, nombre: $0) } }
            .sorted { $0.nombre.localizedCompare($1.nombre) == .orderedAscending }
    }()

    /// El país del iPhone, o Argentina si no se puede saber.
    static var predeterminado: String {
        let codigo = Locale.current.region?.identifier ?? "AR"
        return todos.contains { $0.codigo == codigo } ? codigo : "AR"
    }
}
