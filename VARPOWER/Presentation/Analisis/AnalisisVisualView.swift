import CoreData
import SwiftUI

/// Pantalla de análisis visual: el video con lo que detectó Vision (el esqueleto o, en la banca, los recuadros
/// seguidos), la curva de la cadera o la barra, y el veredicto. Sirve para ver POR QUÉ la app decide lo que decide.
struct AnalisisVisualView: View {
    let video: Video
    /// Instante del video original en el que abrir (el de una falta). nil = el comienzo.
    var momentoInicial: TimeInterval? = nil

    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var reproductor: ReproductorDeAnalisis?
    @State private var extraccion: ExtraccionDePoses?
    /// El recorte de las posiciones guardadas, para recalcular con el mismo al cambiar de levantamiento.
    @State private var rango: ClosedRange<TimeInterval>?
    @State private var modelo: ModeloDeAnalisisVisual?
    @State private var modeloDeBanca: ModeloDeBancaVisual?
    /// El disco seguido en sentadilla y peso muerto (nil si no se marcó): da el recorrido de la barra y la velocidad.
    @State private var seguimientoDelDisco: SeguimientoDeBanca?
    @State private var tipo: TipoLevantamiento = .sentadilla
    @State private var cargado = false

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 12) {
                EncabezadoDePantalla(titulo: "Análisis visual", accion: "Cerrar") { dismiss() }
                if let reproductor, let modeloDeBanca {
                    contenido(reproductor: reproductor, grafico: modeloDeBanca, resumen: modeloDeBanca.resumen) {
                        VideoConMarcas(reproductor: reproductor, modelo: modeloDeBanca)
                    } selector: {
                        EmptyView()
                    }
                } else if let reproductor, let modelo {
                    contenido(reproductor: reproductor, grafico: modelo, resumen: modelo.resumen) {
                        VideoConEsqueleto(reproductor: reproductor, modelo: modelo)
                    } selector: {
                        selectorDeLevantamiento
                    }
                } else if cargado {
                    sinAnalisis
                } else {
                    Spacer()
                    ProgressView().tint(AppTheme.accent)
                    Spacer()
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
        }
        .task { cargar() }
        .onChange(of: tipo) { _, nuevo in recalcular(para: nuevo) }
        .onDisappear { reproductor?.detener() }
    }

    // MARK: - Partes

    private func contenido(
        reproductor: ReproductorDeAnalisis,
        grafico: any DatosDelGrafico,
        resumen: String,
        @ViewBuilder video: () -> some View,
        @ViewBuilder selector: () -> some View
    ) -> some View {
        VStack(spacing: 12) {
            video()
                .frame(maxWidth: .infinity)
                .frame(maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            GraficoDeAnalisis(modelo: grafico, reproductor: reproductor)
                .frame(height: 150)

            controles(reproductor: reproductor)

            selector()

            ScrollView {
                Text(resumen)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 120)
        }
    }

    /// La banca no está: se analiza marcando discos y cadera, no con la pose.
    private var selectorDeLevantamiento: some View {
        Picker("Levantamiento", selection: $tipo) {
            ForEach([TipoLevantamiento.sentadilla, .pesoMuerto], id: \.self) { Text($0.nombre).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private func controles(reproductor: ReproductorDeAnalisis) -> some View {
        HStack(spacing: 22) {
            Button { reproductor.avanzarCuadros(-1) } label: {
                Image(systemName: "backward.frame.fill").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Cuadro anterior")
            Button { reproductor.reproducirOPausar() } label: {
                Image(systemName: reproductor.estaReproduciendo ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .frame(width: 44, height: 44)
                    .background(AppTheme.cardBackground)
                    .clipShape(Circle())
            }
            .accessibilityLabel(reproductor.estaReproduciendo ? "Pausar" : "Reproducir")
            Button { reproductor.avanzarCuadros(1) } label: {
                Image(systemName: "forward.frame.fill").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Cuadro siguiente")

            Menu {
                ForEach([Float(0.25), 0.5, 1], id: \.self) { velocidad in
                    Button(Self.rotulo(velocidad)) { reproductor.cambiarVelocidad(velocidad) }
                }
            } label: {
                Text(Self.rotulo(reproductor.velocidad))
                    .font(.subheadline.monospacedDigit())
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(AppTheme.cardBackground)
                    .clipShape(Capsule())
            }
            .accessibilityLabel("Velocidad: \(Self.rotulo(reproductor.velocidad))")
        }
        .foregroundStyle(AppTheme.textPrimary)
    }

    private var sinAnalisis: some View {
        VStack(spacing: 12) {
            Spacer()
            Text("Este video todavía no tiene un análisis guardado.")
                .font(.headline)
                .foregroundStyle(AppTheme.textPrimary)
            Text("Volvé a la lista, tocá Analizar y elegí el levantamiento. Después vas a poder verlo acá.")
                .multilineTextAlignment(.center)
                .foregroundStyle(AppTheme.textSecondary)
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    // MARK: - Datos

    private func cargar() {
        guard !cargado else { return }
        let servicio = VideoService(context: context)
        // Al analizar de una forma se borra lo guardado de la otra, así que a lo sumo hay una de las dos.
        // Se muestra el recorte con el que se hizo ESE análisis (no el último que se haya elegido).
        let almacenDePoses = AlmacenDePoses(directorio: servicio.directorio)
        if let banca = AlmacenDeBanca(directorio: servicio.directorio).cargar(para: video.id) {
            modeloDeBanca = ModeloDeBancaVisual(seguimiento: banca.seguimiento, duracionDelVideo: video.duracionSegundos, rango: banca.rango)
            reproductor = ReproductorDeAnalisis(url: servicio.urlDelArchivo(de: video), rango: banca.rango)
        } else if let guardado = almacenDePoses.cargar(para: video.id) {
            extraccion = guardado
            rango = almacenDePoses.cargarRango(para: video.id)
            if let anterior = video.intento.flatMap({ TipoLevantamiento(rawValue: $0.tipoLevantamiento) }) { tipo = anterior }
            seguimientoDelDisco = AlmacenDeBanca.deDisco(directorio: servicio.directorio).cargar(para: video.id)?.seguimiento
            modelo = ModeloDeAnalisisVisual(extraccion: guardado, tipo: tipo, duracionDelVideo: video.duracionSegundos, rango: rango, seguimientoDelDisco: seguimientoDelDisco)
            reproductor = ReproductorDeAnalisis(url: servicio.urlDelArchivo(de: video), rango: rango)
        }
        if let momentoInicial { reproductor?.ir(a: momentoInicial) }
        cargado = true
    }

    private func recalcular(para nuevo: TipoLevantamiento) {
        guard let extraccion else { return }
        modelo = ModeloDeAnalisisVisual(extraccion: extraccion, tipo: nuevo, duracionDelVideo: video.duracionSegundos, rango: rango, seguimientoDelDisco: seguimientoDelDisco)
    }

    private static func rotulo(_ velocidad: Float) -> String {
        velocidad == 1 ? "1×" : velocidad == 0.5 ? "½×" : "¼×"
    }
}
