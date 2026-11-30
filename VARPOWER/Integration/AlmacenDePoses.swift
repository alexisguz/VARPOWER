import Foundation
import Vision

/// Formato en disco de las posiciones detectadas en un video (JSON).
/// Se guardan solo las 12 articulaciones del motor, con el NOMBRE del dominio (no el de Vision), para que el
/// archivo siga siendo legible si cambia la API de Vision.
nonisolated struct PosesGuardadas: Codable, Equatable {
    var version = 1
    var cuadrosAnalizados: Int
    /// Segundos del video que se analizaron, si se pidió un rango. nil = todo el video.
    var rangoAnalizado: [Double]?
    var muestras: [Muestra]

    nonisolated struct Muestra: Codable, Equatable {
        /// Segundos desde el inicio del video.
        var t: Double
        /// Nombre de la articulación -> [x, y, confianza]. Coordenadas normalizadas de Vision (origen abajo a la izquierda).
        var j: [String: [Double]]
    }
}

/// Guarda y recupera las posiciones detectadas de cada video, junto al archivo del video
/// (`<id>.poses.json`). Así la pantalla de análisis no necesita volver a pasar el video por Vision.
///
/// Las posiciones son datos personales (el movimiento del atleta): se protegen igual que el video
/// (`FileProtectionType.complete`) y se excluyen del backup de iCloud.
nonisolated struct AlmacenDePoses {
    let directorio: URL

    func url(para idDelVideo: UUID) -> URL {
        directorio.appending(path: "\(idDelVideo.uuidString).poses.json")
    }

    func existe(para idDelVideo: UUID) -> Bool {
        FileManager.default.fileExists(atPath: url(para: idDelVideo).path)
    }

    func guardar(_ extraccion: ExtraccionDePoses, rango: ClosedRange<TimeInterval>? = nil, para idDelVideo: UUID) throws {
        let datos = try JSONEncoder().encode(Self.codificar(extraccion, rango: rango))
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
    func cargar(para idDelVideo: UUID) -> ExtraccionDePoses? {
        leer(para: idDelVideo).map(Self.decodificar)
    }

    /// El recorte con el que se extrajeron las posiciones guardadas. nil = todo el video.
    func cargarRango(para idDelVideo: UUID) -> ClosedRange<TimeInterval>? {
        rangoGuardado(leer(para: idDelVideo)?.rangoAnalizado)
    }

    private func leer(para idDelVideo: UUID) -> PosesGuardadas? {
        guard let datos = try? Data(contentsOf: url(para: idDelVideo)),
              let guardadas = try? JSONDecoder().decode(PosesGuardadas.self, from: datos),
              guardadas.version == 1 else { return nil }
        return guardadas
    }

    func eliminar(para idDelVideo: UUID) {
        try? FileManager.default.removeItem(at: url(para: idDelVideo))
    }

    // MARK: - Conversión

    static func codificar(_ extraccion: ExtraccionDePoses, rango: ClosedRange<TimeInterval>?) -> PosesGuardadas {
        let muestras = extraccion.muestras.map { muestra in
            var articulaciones: [String: [Double]] = [:]
            for (nombreVision, nombreMotor) in TraductorDePose.correspondencias {
                guard let punto = muestra.articulaciones[nombreVision] else { continue }
                articulaciones[String(describing: nombreMotor)] = [Double(punto.ubicacion.x), Double(punto.ubicacion.y), Double(punto.confianza)]
            }
            return PosesGuardadas.Muestra(t: muestra.timestamp, j: articulaciones)
        }
        return PosesGuardadas(
            cuadrosAnalizados: extraccion.cuadrosAnalizados,
            rangoAnalizado: rango.map { [$0.lowerBound, $0.upperBound] },
            muestras: muestras
        )
    }

    static func decodificar(_ guardadas: PosesGuardadas) -> ExtraccionDePoses {
        let porNombre = Dictionary(uniqueKeysWithValues: TraductorDePose.correspondencias.map { (String(describing: $0.motor), $0.vision) })
        let muestras = guardadas.muestras.map { muestra in
            var articulaciones: [VNHumanBodyPoseObservation.JointName: PuntoDetectado] = [:]
            for (nombre, valores) in muestra.j {
                guard let nombreVision = porNombre[nombre], valores.count == 3 else { continue }
                articulaciones[nombreVision] = PuntoDetectado(ubicacion: CGPoint(x: valores[0], y: valores[1]), confianza: Float(valores[2]))
            }
            return MuestraDePose(timestamp: muestra.t, articulaciones: articulaciones)
        }
        return ExtraccionDePoses(muestras: muestras, cuadrosAnalizados: guardadas.cuadrosAnalizados)
    }
}
