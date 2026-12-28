import CoreData
import SwiftUI

struct PrepararAnalisisView: View {
    let url: URL
    let video: Video
    let tipo: TipoLevantamiento
    let onAnalizar: (ClosedRange<TimeInterval>?, MarcasDeBanca?) -> Void

    @Environment(\.dismiss) private var dismiss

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
        try? almacen.guardar(rango, para: video.id)
        tramoElegido = SeleccionDeRecorte(duracion: video.duracionSegundos, rango: rango)
    }
}
