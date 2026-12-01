import Foundation

/// Lo que hace falta para volver a mostrar un resultado y que las violaciones guardadas no cuentan: el estado de
/// cada regla (así no se da ninguna por cumplida por descarte), los avisos y los datos del tramo analizado.
/// Se guarda como texto en `Intento.detalle`.
struct DetalleDelResultado: Equatable {
    enum Estado: String, Codable {
        case cumple, noCumple, noEvaluable
    }

    struct Regla: Equatable {
        let regla: ReglaIPF
        let estado: Estado
    }

    /// En el orden en que las evaluó el motor de reglas.
    let reglas: [Regla]
    let advertencias: [AdvertenciaRegla]
    let repeticionesDetectadas: Int
    let ascensoCompleto: Bool

    init(_ resultado: ResultadoValidacion, repeticionesDetectadas: Int, ascensoCompleto: Bool) {
        reglas = resultado.reglas.map { evaluacion in
            switch evaluacion.estado {
            case .cumple: return Regla(regla: evaluacion.regla, estado: .cumple)
            case .noCumple: return Regla(regla: evaluacion.regla, estado: .noCumple)
            case .noEvaluable: return Regla(regla: evaluacion.regla, estado: .noEvaluable)
            }
        }
        advertencias = resultado.advertencias
        self.repeticionesDetectadas = repeticionesDetectadas
        self.ascensoCompleto = ascensoCompleto
    }

    func reglas(en estado: Estado) -> [ReglaIPF] {
        reglas.filter { $0.estado == estado }.map(\.regla)
    }

    // MARK: - Texto

    private struct Archivo: Codable {
        struct Regla: Codable {
            var regla: String
            var estado: Estado
        }
        struct Aviso: Codable {
            var tipo: String
            var valor: Double
        }

        var version = 1
        var reglas: [Regla]
        var advertencias: [Aviso]
        var repeticionesDetectadas: Int
        var ascensoCompleto: Bool
    }

    private static let barraNoVolvio = "barraNoVolvioALaPlataforma"

    func comoTexto() -> String? {
        let archivo = Archivo(
            reglas: reglas.map { Archivo.Regla(regla: $0.regla.rawValue, estado: $0.estado) },
            advertencias: advertencias.map { advertencia in
                switch advertencia {
                case .barraNoVolvioALaPlataforma(let diferencia):
                    return Archivo.Aviso(tipo: Self.barraNoVolvio, valor: diferencia)
                }
            },
            repeticionesDetectadas: repeticionesDetectadas,
            ascensoCompleto: ascensoCompleto
        )
        guard let datos = try? JSONEncoder().encode(archivo) else { return nil }
        return String(data: datos, encoding: .utf8)
    }

    /// nil si no hay texto o no se entiende por completo: es preferible no mostrar el detalle a mostrarlo a medias.
    init?(texto: String?) {
        guard let datos = texto?.data(using: .utf8),
              let archivo = try? JSONDecoder().decode(Archivo.self, from: datos),
              archivo.version == 1, !archivo.reglas.isEmpty else { return nil }
        var reglas: [Regla] = []
        for guardada in archivo.reglas {
            guard let regla = ReglaIPF(rawValue: guardada.regla) else { return nil }
            reglas.append(Regla(regla: regla, estado: guardada.estado))
        }
        var advertencias: [AdvertenciaRegla] = []
        for aviso in archivo.advertencias {
            guard aviso.tipo == Self.barraNoVolvio else { return nil }
            advertencias.append(.barraNoVolvioALaPlataforma(diferencia: aviso.valor))
        }
        self.reglas = reglas
        self.advertencias = advertencias
        repeticionesDetectadas = archivo.repeticionesDetectadas
        ascensoCompleto = archivo.ascensoCompleto
    }
}
