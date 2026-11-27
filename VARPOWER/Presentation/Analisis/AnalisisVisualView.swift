import CoreData
import SwiftUI

/// Pantalla de análisis visual: el video con el esqueleto que detectó Vision, la curva de la cadera (o la barra)
/// y el veredicto del motor de reglas. Sirve para ver POR QUÉ la app decide lo que decide.
struct AnalisisVisualView: View {
    let video: Video

    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var reproductor: ReproductorDeAnalisis?
    @State private var extraccion: ExtraccionDePoses?
    @State private var modelo: ModeloDeAnalisisVisual?
    @State private var tipo: TipoLevantamiento = .sentadilla
    @State private var cargado = false

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 12) {
                encabezado
                if let reproductor, let modelo {
                    contenido(reproductor: reproductor, modelo: modelo)
                } else if cargado {
                    sinAnalisis
                } else {
                    Spacer()
                    ProgressView().tint(AppTheme.accent)
                    Spacer()
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .task { cargar() }
        .onChange(of: tipo) { _, nuevo in recalcular(para: nuevo) }
        .onDisappear { reproductor?.detener() }
    }

    // MARK: - Partes

    private var encabezado: some View {
        HStack {
            Text("Análisis visual")
                .font(.title3.bold())
                .foregroundColor(AppTheme.accent)
            Spacer()
            Button("Cerrar") { dismiss() }
                .foregroundColor(AppTheme.accent)
        }
    }

    private func contenido(reproductor: ReproductorDeAnalisis, modelo: ModeloDeAnalisisVisual) -> some View {
        VStack(spacing: 12) {
            VideoConEsqueleto(reproductor: reproductor, modelo: modelo)
                .frame(maxWidth: .infinity)
                .frame(maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            GraficoDeAnalisis(modelo: modelo, reproductor: reproductor)
                .frame(height: 150)

            controles(reproductor: reproductor)

            Picker("Levantamiento", selection: $tipo) {
                ForEach(TipoLevantamiento.todos, id: \.self) { Text($0.nombre).tag($0) }
            }
            .pickerStyle(.segmented)

            ScrollView {
                Text(modelo.resumen)
                    .font(.footnote)
                    .foregroundColor(AppTheme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 110)
        }
    }

    private func controles(reproductor: ReproductorDeAnalisis) -> some View {
        HStack(spacing: 22) {
            Button { reproductor.avanzarCuadros(-1) } label: { Image(systemName: "backward.frame.fill") }
            Button { reproductor.reproducirOPausar() } label: {
                Image(systemName: reproductor.estaReproduciendo ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .frame(width: 44, height: 44)
                    .background(AppTheme.cardBackground)
                    .clipShape(Circle())
            }
            Button { reproductor.avanzarCuadros(1) } label: { Image(systemName: "forward.frame.fill") }

            Menu {
                ForEach([Float(0.25), 0.5, 1], id: \.self) { velocidad in
                    Button(Self.rotulo(velocidad)) { reproductor.cambiarVelocidad(velocidad) }
                }
            } label: {
                Text(Self.rotulo(reproductor.velocidad))
                    .font(.subheadline.monospacedDigit())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(AppTheme.cardBackground)
                    .clipShape(Capsule())
            }
        }
        .foregroundColor(AppTheme.textPrimary)
    }

    private var sinAnalisis: some View {
        VStack(spacing: 12) {
            Spacer()
            Text("Este video todavía no tiene un análisis guardado.")
                .font(.headline)
                .foregroundColor(AppTheme.textPrimary)
            Text("Volvé a la lista, tocá Analizar y elegí el levantamiento. Después vas a poder verlo acá.")
                .multilineTextAlignment(.center)
                .foregroundColor(AppTheme.textSecondary)
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    // MARK: - Datos

    private func cargar() {
        guard !cargado else { return }
        let servicio = VideoService(context: context)
        if let guardado = AlmacenDePoses(directorio: servicio.directorio).cargar(para: video.id) {
            extraccion = guardado
            if let anterior = video.intento.flatMap({ TipoLevantamiento(rawValue: $0.tipoLevantamiento) }) { tipo = anterior }
            modelo = ModeloDeAnalisisVisual(extraccion: guardado, tipo: tipo, duracionDelVideo: video.duracionSegundos)
            reproductor = ReproductorDeAnalisis(url: servicio.urlDelArchivo(de: video))
        }
        cargado = true
    }

    private func recalcular(para nuevo: TipoLevantamiento) {
        guard let extraccion else { return }
        modelo = ModeloDeAnalisisVisual(extraccion: extraccion, tipo: nuevo, duracionDelVideo: video.duracionSegundos)
    }

    private static func rotulo(_ velocidad: Float) -> String {
        velocidad == 1 ? "1×" : velocidad == 0.5 ? "½×" : "¼×"
    }
}
