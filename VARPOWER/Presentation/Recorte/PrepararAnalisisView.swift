import CoreData
import SwiftUI

/// Los pasos previos a un análisis, en una sola pantalla: recortar el video y marcar el disco dentro de ese tramo
/// (en press de banca, también el disco del otro lado y la cadera). En sentadilla y peso muerto el marcado se puede
/// omitir: el análisis sale igual, solo que sin recorrido de la barra ni velocidad.
struct PrepararAnalisisView: View {
    let url: URL
    let video: Video
    let tipo: TipoLevantamiento
    /// El recorte y lo marcado. Lo marcado es nil solo si se omitió el disco (sentadilla y peso muerto).
    let onAnalizar: (ClosedRange<TimeInterval>?, MarcasDeBanca?) -> Void

    @Environment(\.dismiss) private var dismiss

    /// El tramo ya elegido, cuando se pasa a marcar.
    @State private var tramoElegido: SeleccionDeRecorte?

    private var almacen: AlmacenDeRecorte {
        AlmacenDeRecorte(directorio: url.deletingLastPathComponent())
    }

    var body: some View {
        if let tramo = tramoElegido {
            MarcarBancaView(url: url, duracion: video.duracionSegundos, tipo: tipo, rango: tramo.rango) { marcas in
                onAnalizar(tramo.rango, marcas)
            }
        } else {
            RecortarVideoView(
                url: url,
                duracion: video.duracionSegundos,
                rango: almacen.cargar(para: video.id),
                titulo: "Recortar · \(tipo.nombre)",
                onContinuar: continuar,
                onCancelar: { dismiss() }
            )
        }
    }

    private func continuar(_ rango: ClosedRange<TimeInterval>?) {
        // Si no se pudiera guardar, solo se pierde la comodidad de que quede recordado: el análisis usa `rango`.
        try? almacen.guardar(rango, para: video.id)
        tramoElegido = SeleccionDeRecorte(duracion: video.duracionSegundos, rango: rango)
    }
}
