import Foundation

nonisolated struct BancaGuardada: Codable, Equatable, Sendable {
    var version = 1
    var marcas: MarcasDeBanca
    var seguimiento: SeguimientoDeBanca
    var rangoAnalizado: [Double]?

    var rango: ClosedRange<TimeInterval>? { rangoGuardado(rangoAnalizado) }
}

nonisolated func rangoGuardado(_ valores: [Double]?) -> ClosedRange<TimeInterval>? {
    guard let valores, valores.count == 2, valores[0] >= 0, valores[1] > valores[0] else { return nil }
    return valores[0]...valores[1]
}

nonisolated struct AlmacenDeBanca {
    let directorio: URL
    var sufijo = "banca"

    static func deDisco(directorio: URL) -> AlmacenDeBanca {
        AlmacenDeBanca(directorio: directorio, sufijo: "disco")
    }

    func url(para idDelVideo: UUID) -> URL {
        directorio.appending(path: "\(idDelVideo.uuidString).\(sufijo).json")
    }

    func existe(para idDelVideo: UUID) -> Bool {
        FileManager.default.fileExists(atPath: url(para: idDelVideo).path)
    }

    func guardar(_ banca: BancaGuardada, para idDelVideo: UUID) throws {
        let datos = try JSONEncoder().encode(banca)
        try FileManager.default.createDirectory(at: directorio, withIntermediateDirectories: true)
        let destino = url(para: idDelVideo)
        try datos.write(to: destino, options: .atomic)

        var recursos = URLResourceValues()
        recursos.isExcludedFromBackup = true
        var archivo = destino
        try? archivo.setResourceValues(recursos)
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: destino.path)
    }

    func cargar(para idDelVideo: UUID) -> BancaGuardada? {
        guard let datos = try? Data(contentsOf: url(para: idDelVideo)),
              let guardada = try? JSONDecoder().decode(BancaGuardada.self, from: datos),
              guardada.version == 1 else { return nil }
        return guardada
    }

    func eliminar(para idDelVideo: UUID) {
        try? FileManager.default.removeItem(at: url(para: idDelVideo))
    }
}
