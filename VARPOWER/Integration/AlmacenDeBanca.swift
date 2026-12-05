import Foundation

/// Lo que se guarda de un análisis de banca: lo que marcó el atleta y lo que se siguió.
nonisolated struct BancaGuardada: Codable, Equatable, Sendable {
    var version = 1
    var marcas: MarcasDeBanca
    var seguimiento: SeguimientoDeBanca
    /// El recorte con el que se analizó, en segundos. nil = todo el video (y en los análisis anteriores al recorte).
    var rangoAnalizado: [Double]?

    var rango: ClosedRange<TimeInterval>? { rangoGuardado(rangoAnalizado) }
}

/// Un rango guardado como [inicio, fin]. nil si no hay o no tiene sentido.
nonisolated func rangoGuardado(_ valores: [Double]?) -> ClosedRange<TimeInterval>? {
    guard let valores, valores.count == 2, valores[0] >= 0, valores[1] > valores[0] else { return nil }
    return valores[0]...valores[1]
}

/// Guarda y recupera el seguimiento de cada video de banca, junto al archivo del video (`<id>.banca.json`), para
/// que el visor no tenga que volver a procesarlo. Igual que las poses, son datos del movimiento del atleta: se
/// protegen con `FileProtectionType.complete` y se excluyen del backup de iCloud.
nonisolated struct AlmacenDeBanca {
    let directorio: URL
    /// "banca" para el seguimiento de un press de banca. "disco" para el del disco marcado en sentadilla y peso muerto
    /// (mismo formato, pero en archivo aparte: ahí el análisis sale de la pose y el disco solo da la barra y la velocidad).
    var sufijo = "banca"

    /// El almacén del disco que se sigue en la sentadilla y el peso muerto.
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

    /// nil si no hay archivo o está dañado (se trata igual: no hay análisis guardado).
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
