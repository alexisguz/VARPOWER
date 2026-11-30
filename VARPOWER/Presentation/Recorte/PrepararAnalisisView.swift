import CoreData
import SwiftUI

/// Los pasos previos a un análisis, en una sola pantalla: recortar el video y, en press de banca, marcar los
/// discos y la cadera dentro de ese tramo.
struct PrepararAnalisisView: View {
    let url: URL
    let video: Video
    let tipo: TipoLevantamiento
    let onAnalizar: (ClosedRange<TimeInterval>?) -> Void
    let onAnalizarBanca: (MarcasDeBanca, ClosedRange<TimeInterval>?) -> Void

    @Environment(\.dismiss) private var dismiss

    /// Solo en banca: el tramo ya elegido, cuando se pasa a marcar.
    @State private var tramoElegido: SeleccionDeRecorte?

    private var almacen: AlmacenDeRecorte {
        AlmacenDeRecorte(directorio: url.deletingLastPathComponent())
    }

    var body: some View {
        if let tramo = tramoElegido {
            MarcarBancaView(url: url, duracion: video.duracionSegundos, rango: tramo.rango) { marcas in
                onAnalizarBanca(marcas, tramo.rango)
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
        if tipo == .pressBanca {
            tramoElegido = SeleccionDeRecorte(duracion: video.duracionSegundos, rango: rango)
        } else {
            onAnalizar(rango)
            dismiss()
        }
    }
}
