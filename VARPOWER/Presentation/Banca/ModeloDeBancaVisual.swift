import CoreGraphics
import Foundation

/// Todo lo que necesita el visor para un press de banca, calculado a partir del seguimiento guardado.
/// Es un tipo puro (sin SwiftUI ni AVFoundation) para poder probarlo con datos reales.
struct ModeloDeBancaVisual: DatosDelGrafico {
    let seguimiento: SeguimientoDeBanca
    let curva: [MuestraDeAltura]
    let evaluacion: Result<EvaluacionDeBanca, ErrorDeEvaluacion>
    let marcas: [MarcaDeAnalisis]
    let duracion: TimeInterval
    let rango: ClosedRange<TimeInterval>?
    /// El recorrido del disco cercano (el de la barra) y su velocidad.
    let disco: DatosDelDisco?

    init(seguimiento: SeguimientoDeBanca, duracionDelVideo: TimeInterval? = nil, rango: ClosedRange<TimeInterval>? = nil) {
        self.seguimiento = seguimiento
        self.rango = rango
        self.curva = curvaDeLaBarra(seguimiento)
        self.duracion = max(duracionDelVideo ?? 0, curva.last?.timestamp ?? 0)
        let evaluacion = evaluarBanca(seguimiento)
        self.evaluacion = evaluacion
        if case .success(let evaluado) = evaluacion {
            self.marcas = Self.calcularMarcas(evaluado)
            self.disco = DatosDelDisco(seguimiento: seguimiento, tipo: .pressBanca, tramo: evaluado.segmento)
        } else {
            self.marcas = []
            self.disco = DatosDelDisco(seguimiento: seguimiento, tipo: .pressBanca, tramo: nil)
        }
    }

    var tramo: SegmentoDeIntento? {
        if case .success(let evaluado) = evaluacion { return evaluado.segmento }
        return nil
    }

    var nombreDeLaCurva: String { "Altura del disco" }

    /// Un recuadro para dibujar sobre el video.
    struct Recuadro: Equatable {
        let objeto: PasoDeMarcado
        let caja: CGRect
    }

    /// Dónde estaba cada objeto seguido en un instante. Si en ese momento no había dato (antes de la marca, o porque
    /// se perdió), no se dibuja.
    func recuadros(en tiempo: TimeInterval, tolerancia: TimeInterval = 0.1) -> [Recuadro] {
        let series: [(PasoDeMarcado, [PosicionSeguida])] = [
            (.discoCercano, seguimiento.discoCercano),
            (.discoLejano, seguimiento.discoLejano),
            (.cadera, seguimiento.cadera)
        ]
        return series.compactMap { objeto, posiciones in
            guard let cercana = posiciones.min(by: { abs($0.tiempo - tiempo) < abs($1.tiempo - tiempo) }),
                  abs(cercana.tiempo - tiempo) <= tolerancia else { return nil }
            return Recuadro(objeto: objeto, caja: cercana.caja)
        }
    }

    var resumen: String {
        switch evaluacion {
        case .success(let evaluado):
            var lineas = [evaluado.validacion.resumen, ""]
            let fragmento = FragmentoDeVideo(rango: rango, duracionDelVideo: duracion)
            lineas.append(String(format: "Tramo analizado: %.1f s a %.1f s.", fragmento.relativo(evaluado.segmento.inicio), fragmento.relativo(evaluado.segmento.fin)))
            lineas.append(contentsOf: Self.mediciones(evaluado))
            if let resumenDelDisco = disco?.resumen { lineas.append(resumenDelDisco) }
            return lineas.joined(separator: "\n")
        case .failure(let error):
            return AnalizarVideoService.errorDeAnalisis(error, tipo: .pressBanca).errorDescription ?? ""
        }
    }

    /// Los números detrás del veredicto, para poder discutirlo mirando el video.
    private static func mediciones(_ evaluado: EvaluacionDeBanca) -> [String] {
        func porcentaje(_ medicion: Double?) -> String {
            medicion.map { "\(Int(($0 * 100).rounded()))%" } ?? "sin dato"
        }
        var lineas: [String] = []
        if let pausa = evaluado.pausa { lineas.append(String(format: "Barra quieta en el pecho: %.2f s.", pausa.duracion)) }
        lineas.append("Mayor bajada al empujar: disco cercano \(porcentaje(evaluado.descensoCercano?.caida)), lejano \(porcentaje(evaluado.descensoLejano?.caida)).")
        lineas.append("Mayor subida de la cadera: \(porcentaje(evaluado.cadera?.subida)) del diámetro del disco.")
        return lineas
    }

    private static func calcularMarcas(_ evaluado: EvaluacionDeBanca) -> [MarcaDeAnalisis] {
        var marcas = [MarcaDeAnalisis(tipo: .extremo, tiempo: evaluado.segmento.tiempoDelExtremo, titulo: "Pecho")]
        for violacion in evaluado.validacion.violaciones {
            switch violacion {
            case .sinPausaEnPecho:
                marcas.append(MarcaDeAnalisis(tipo: .violacion, tiempo: evaluado.pausa?.inicio ?? evaluado.segmento.tiempoDelExtremo, titulo: "Sin pausa", regla: .pausaEnPecho))
            case .descensoEnLaSubida(_, let ladoLejano):
                if let medicion = ladoLejano ? evaluado.descensoLejano : evaluado.descensoCercano {
                    marcas.append(MarcaDeAnalisis(tipo: .violacion, tiempo: medicion.tiempo, titulo: "Descenso", regla: .descensoEnLaSubida))
                }
            case .gluteosDespegados:
                if let medicion = evaluado.cadera {
                    marcas.append(MarcaDeAnalisis(tipo: .violacion, tiempo: medicion.tiempo, titulo: "Glúteos", regla: .gluteosEnBanco))
                }
            default:
                break
            }
        }
        return marcas
    }
}
