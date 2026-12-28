import Foundation

nonisolated struct AlmacenDeRecorte {
    private struct Guardado: Codable {
        var inicio: Double
        var fin: Double
    }

    let directorio: URL

    func url(para idDelVideo: UUID) -> URL {
        directorio.appending(path: "\(idDelVideo.uuidString).recorte.json")
    }

    func guardar(_ rango: ClosedRange<TimeInterval>?, para idDelVideo: UUID) throws {
        let destino = url(para: idDelVideo)
        guard let rango else {
            if FileManager.default.fileExists(atPath: destino.path) {
                try FileManager.default.removeItem(at: destino)
            }
            return
        }
        let datos = try JSONEncoder().encode(Guardado(inicio: rango.lowerBound, fin: rango.upperBound))
        try FileManager.default.createDirectory(at: directorio, withIntermediateDirectories: true)
        try datos.write(to: destino, options: .atomic)

        var recursos = URLResourceValues()
        recursos.isExcludedFromBackup = true
        var archivo = destino
        try? archivo.setResourceValues(recursos)
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: destino.path)
    }

    func cargar(para idDelVideo: UUID) -> ClosedRange<TimeInterval>? {
        guard let datos = try? Data(contentsOf: url(para: idDelVideo)),
              let guardado = try? JSONDecoder().decode(Guardado.self, from: datos),
              guardado.inicio >= 0, guardado.fin > guardado.inicio else { return nil }
        return guardado.inicio...guardado.fin
    }
}
