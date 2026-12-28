import Foundation

enum VideoDelResultado: Equatable {
    case noHay
    case deEsteResultado(momentos: [ReglaIPF: TimeInterval])
    case noCoincide

    private static let tolerancia: TimeInterval = 0.05

    var momentos: [ReglaIPF: TimeInterval] {
        if case .deEsteResultado(let momentos) = self { return momentos }
        return [:]
    }

    var esDeEsteResultado: Bool {
        if case .deEsteResultado = self { return true }
        return false
    }

    var hayAlgoParaVer: Bool { self != .noHay }

    static func buscar(para video: Video, en directorio: URL) -> VideoDelResultado {
        guard let intento = video.intento,
              let tipo = TipoLevantamiento(rawValue: intento.tipoLevantamiento) else { return .noHay }
        let banca = AlmacenDeBanca(directorio: directorio).cargar(para: video.id)
        let almacenDePoses = AlmacenDePoses(directorio: directorio)
        let poses = almacenDePoses.cargar(para: video.id)
        guard banca != nil || poses != nil else { return .noHay }

        if tipo == .pressBanca {
            guard let banca else { return .noCoincide }
            let modelo = ModeloDeBancaVisual(seguimiento: banca.seguimiento, duracionDelVideo: video.duracionSegundos, rango: banca.rango)
            guard case .success(let evaluado) = modelo.evaluacion else { return .noCoincide }
            return comparar(intento, segmento: evaluado.segmento, marcas: modelo.marcas, violaciones: evaluado.validacion.violaciones)
        }

        guard banca == nil, let poses else { return .noCoincide }
        let modelo = ModeloDeAnalisisVisual(
            extraccion: poses, tipo: tipo, duracionDelVideo: video.duracionSegundos,
            rango: almacenDePoses.cargarRango(para: video.id)
        )
        guard case .success(let evaluado) = modelo.evaluacion else { return .noCoincide }
        return comparar(intento, segmento: evaluado.segmento, marcas: modelo.marcas, violaciones: evaluado.validacion.violaciones)
    }

    private static func comparar(
        _ intento: Intento,
        segmento: SegmentoDeIntento,
        marcas: [MarcaDeAnalisis],
        violaciones: [ViolacionRegla]
    ) -> VideoDelResultado {
        let guardadas = Set(ViolacionMapper.violacionesDeDominio(intento.violaciones).compactMap(\.regla))
        let recalculadas = Set(violaciones.compactMap(\.regla))
        guard abs(segmento.inicio - intento.inicioSegundos) <= tolerancia,
              abs(segmento.fin - intento.finSegundos) <= tolerancia,
              guardadas == recalculadas else { return .noCoincide }

        var momentos: [ReglaIPF: TimeInterval] = [:]
        for regla in guardadas {
            if let marca = marcas.first(where: { $0.regla == regla }) {
                momentos[regla] = marca.tiempo
            } else if regla == .bloqueoDeRodillas {
                momentos[regla] = marcas.first(where: { $0.tipo == .extremo })?.tiempo
            }
        }
        return .deEsteResultado(momentos: momentos)
    }
}
