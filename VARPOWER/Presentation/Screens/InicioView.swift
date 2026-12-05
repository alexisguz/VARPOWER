import CoreData
import PhotosUI
import SwiftUI

/// Pantalla de inicio (Ilustración 8): el resumen, los videos del atleta con su resultado y el acceso a analizar uno nuevo.
/// Acá también arranca todo el recorrido: elegir de la galería, datos del levantamiento, recorte y análisis.
struct InicioView: View {
    let atleta: Atleta
    let onCerrarSesion: () -> Void

    @Environment(\.managedObjectContext) private var context
    @Environment(\.dynamicTypeSize) private var tamañoDeLetra

    @FetchRequest private var videos: FetchedResults<Video>
    @State private var filtro: TipoLevantamiento?

    // Grabar, o elegir y cargar el video
    @State private var mostrandoLaCamara = false
    @State private var grabadoPendiente: URL?
    @State private var abrirLaGaleriaAlCerrar = false
    @State private var eligiendo = false
    @State private var seleccion: PhotosPickerItem?
    @State private var preparandoVideo = false
    @State private var elegido: ElegidoParaAnalizar?
    @State private var temporalSinUsar: URL?
    @State private var importando = false

    // Recorte y análisis
    @State private var preparacionPendiente: AnalisisPorPreparar?
    @State private var porPreparar: AnalisisPorPreparar?
    @State private var analizandoID: UUID?

    // Resultado
    @State private var videoConResultado: Video?
    /// Elegido en la pantalla de resultado: se abre recién cuando esa pantalla terminó de cerrarse.
    @State private var reanalisisPendiente: AnalisisPorPreparar?

    // Acciones sobre un video de la lista
    @State private var videoSinAnalizar: Video?
    @State private var videoPorEliminar: Video?
    @State private var videoParaEditarElPeso: Video?
    @State private var mensajeDeError: String?

    init(atleta: Atleta, onCerrarSesion: @escaping () -> Void) {
        self.atleta = atleta
        self.onCerrarSesion = onCerrarSesion
        _videos = FetchRequest(
            sortDescriptors: [NSSortDescriptor(keyPath: \Video.fechaCaptura, ascending: false)],
            predicate: NSPredicate(format: "atleta == %@", atleta)
        )
    }

    private var modelo: ModeloDeInicio { ModeloDeInicio(videos: Array(videos)) }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            contenido
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                PrimaryButton(title: "Grabar video", icono: "camera") { mostrandoLaCamara = true }
                SecondaryButton(title: "Elegir de la galería", icono: "photo") { eligiendo = true }
            }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .background(AppTheme.background)
        }
        .overlay {
            if preparandoVideo || analizandoID != nil {
                bloqueoMientrasTrabaja
            }
        }
        .fullScreenCover(isPresented: $mostrandoLaCamara, onDismiss: alCerrarLaCamara) {
            CapturaView(
                alGrabar: { archivo in
                    grabadoPendiente = archivo
                    mostrandoLaCamara = false
                },
                alElegirDeLaGaleria: {
                    abrirLaGaleriaAlCerrar = true
                    mostrandoLaCamara = false
                },
                alCerrar: { mostrandoLaCamara = false }
            )
        }
        .photosPicker(isPresented: $eligiendo, selection: $seleccion, matching: .videos)
        .onChange(of: seleccion) { _, nuevo in
            guard let nuevo else { return }
            Task { await cargarDeLaGaleria(nuevo) }
        }
        .sheet(item: $elegido, onDismiss: alCerrarLosDatos) { pedido in
            DatosDelLevantamientoView(
                url: pedido.url,
                importando: importando,
                onContinuar: { peso, tipo in
                    Task { await importar(pedido.url, peso: peso, tipo: tipo) }
                },
                onCancelar: { elegido = nil }
            )
        }
        .fullScreenCover(item: $porPreparar) { pedido in
            PrepararAnalisisView(
                url: VideoService(context: context).urlDelArchivo(de: pedido.video),
                video: pedido.video,
                tipo: pedido.tipo,
                onAnalizar: { rango, marcas in
                    if pedido.tipo == .pressBanca {
                        // La banca no se puede analizar sin marcas: la pantalla de marcado no deja omitirlas.
                        guard let marcas else { return }
                        Task { await analizarBanca(pedido.video, marcas: marcas, rango: rango) }
                    } else {
                        Task { await analizar(pedido.video, como: pedido.tipo, rango: rango, disco: marcas) }
                    }
                }
            )
        }
        .fullScreenCover(item: $videoConResultado, onDismiss: {
            porPreparar = reanalisisPendiente
            reanalisisPendiente = nil
        }) { video in
            ResultadoView(video: video) { tipo in
                reanalisisPendiente = AnalisisPorPreparar(video: video, tipo: tipo)
            }
            .environment(\.managedObjectContext, context)
        }
        .sheet(item: $videoParaEditarElPeso) { video in
            EditarPesoView(
                pesoActual: video.pesoEnKilos,
                onGuardar: { peso in
                    guardarPeso(peso, de: video)
                    videoParaEditarElPeso = nil
                },
                onCancelar: { videoParaEditarElPeso = nil }
            )
            .presentationDetents([.medium])
        }
        .confirmationDialog("¿Qué levantamiento es?", isPresented: Binding(
            get: { videoSinAnalizar != nil },
            set: { if !$0 { videoSinAnalizar = nil } }
        ), titleVisibility: .visible) {
            ForEach(TipoLevantamiento.todos, id: \.self) { tipo in
                Button(tipo.nombre) {
                    if let video = videoSinAnalizar { porPreparar = AnalisisPorPreparar(video: video, tipo: tipo) }
                }
            }
        }
        .confirmationDialog("¿Eliminar este video?", isPresented: Binding(
            get: { videoPorEliminar != nil },
            set: { if !$0 { videoPorEliminar = nil } }
        ), titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                if let video = videoPorEliminar { eliminar(video) }
            }
        } message: {
            Text("Se borran el video y su análisis. No se puede deshacer.")
        }
        .alert("No se pudo completar la operación", isPresented: Binding(
            get: { mensajeDeError != nil },
            set: { if !$0 { mensajeDeError = nil } }
        )) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(mensajeDeError ?? "")
        }
    }

    // MARK: - Contenido

    private var contenido: some View {
        let filas = modelo.filas(de: filtro)
        return List {
            Group {
                encabezado
                if !modelo.filas.isEmpty {
                    resumen
                    filtros
                    Text("Últimos intentos")
                        .font(.headline)
                        .foregroundStyle(AppTheme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 4)
                }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 6, leading: 24, bottom: 6, trailing: 24))

            if modelo.filas.isEmpty {
                estadoVacio
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else if filas.isEmpty {
                Text("Todavía no hay intentos de \(filtro?.nombre.lowercased() ?? "este levantamiento").")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textSecondary)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 24, bottom: 6, trailing: 24))
            }

            ForEach(filas) { fila in
                filaDelVideo(fila)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: 24, bottom: 4, trailing: 24))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private var encabezado: some View {
        HStack {
            MarcaVarpower()
            Spacer()
            Menu {
                Text("\(atleta.nombre) \(atleta.apellido)")
                Button("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right", action: onCerrarSesion)
            } label: {
                Image(systemName: "person.crop.circle")
                    .font(.title)
                    .foregroundStyle(AppTheme.textSecondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Perfil y cerrar sesión")
        }
    }

    private var resumen: some View {
        let datos = modelo.resumen(de: filtro)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Hola, \(atleta.nombre)")
                .font(.title.bold())
                .foregroundStyle(AppTheme.textPrimary)
            HStack(spacing: 8) {
                numero(datos.intentos, "Intentos", AppTheme.textPrimary)
                numero(datos.validos, "Válidos", AppTheme.veredictoValido)
                numero(datos.nulos, "Nulos", AppTheme.veredictoNulo)
            }
        }
    }

    private func numero(_ cantidad: Int, _ rotulo: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(cantidad)")
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
            Text(rotulo)
                .font(.footnote)
                .foregroundStyle(AppTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private var filtros: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], alignment: .leading, spacing: 8) {
            filtro("Todos", nil)
            ForEach(TipoLevantamiento.todos, id: \.self) { filtro($0.nombre, $0) }
        }
    }

    private func filtro(_ titulo: String, _ valor: TipoLevantamiento?) -> some View {
        let activo = filtro == valor
        return Button { filtro = valor } label: {
            Text(titulo)
                .font(.subheadline.weight(activo ? .semibold : .regular))
                .foregroundStyle(AppTheme.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(activo ? AppTheme.botonPrincipal : Color.clear)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(activo ? AppTheme.accent : AppTheme.bordeDeCampo, lineWidth: 1.5))
        }
        // Dentro de una fila de `List`, el estilo por defecto activa TODOS los botones de la fila con un solo toque.
        .buttonStyle(.plain)
        .accessibilityAddTraits(activo ? .isSelected : [])
    }

    private var estadoVacio: some View {
        VStack(spacing: 10) {
            Image(systemName: "video.badge.plus")
                .font(.system(size: 44))
                .foregroundStyle(AppTheme.textoDeAcento)
                .accessibilityHidden(true)
            Text("Analizá tu primer levantamiento")
                .font(.title3.weight(.semibold))
                .foregroundStyle(AppTheme.textPrimary)
                .multilineTextAlignment(.center)
            Text("Grabá un levantamiento o elegí un video de la galería, y te mostramos qué reglas cumplís y cuáles no.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 24)
    }

    private var bloqueoMientrasTrabaja: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            ProgressView(analizandoID != nil ? "Analizando…" : "Preparando el video…")
                .tint(AppTheme.accent)
                .foregroundStyle(AppTheme.textPrimary)
                .padding(24)
                .background(AppTheme.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    // MARK: - Fila de un video

    private func filaDelVideo(_ fila: FilaDelHistorial) -> some View {
        let video = videos.first { $0.id == fila.id }
        return Button {
            guard let video else { return }
            if video.intento != nil { videoConResultado = video } else { videoSinAnalizar = video }
        } label: {
            FilaView(fila: fila, enColumna: tamañoDeLetra.isAccessibilitySize)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button("Eliminar", systemImage: "trash", role: .destructive) { videoPorEliminar = video }
            Button("Editar peso", systemImage: "scalemass") { videoParaEditarElPeso = video }
                .tint(AppTheme.botonPrincipal)
        }
        .contextMenu {
            Button("Editar peso", systemImage: "scalemass") { videoParaEditarElPeso = video }
            Button("Eliminar", systemImage: "trash", role: .destructive) { videoPorEliminar = video }
        }
        .accessibilityAction(named: "Editar peso") { videoParaEditarElPeso = video }
        .accessibilityAction(named: "Eliminar") { videoPorEliminar = video }
    }

    // MARK: - Acciones

    private func cargarDeLaGaleria(_ item: PhotosPickerItem) async {
        preparandoVideo = true
        defer {
            preparandoVideo = false
            seleccion = nil
        }
        do {
            guard let cargado = try await item.loadTransferable(type: VideoSeleccionado.self) else {
                mensajeDeError = VideoError.videoInvalido.localizedDescription
                return
            }
            temporalSinUsar = cargado.url
            elegido = ElegidoParaAnalizar(url: cargado.url)
        } catch {
            mensajeDeError = error.localizedDescription
        }
    }

    private func importar(_ url: URL, peso: Double, tipo: TipoLevantamiento) async {
        importando = true
        defer { importando = false }
        do {
            let video = try await VideoService(context: context).importarVideo(desde: url, de: atleta, pesoKg: peso, moverArchivo: true)
            temporalSinUsar = nil
            // El recorte se abre cuando la hoja de datos terminó de cerrarse.
            preparacionPendiente = AnalisisPorPreparar(video: video, tipo: tipo)
            elegido = nil
        } catch {
            mensajeDeError = error.localizedDescription
        }
    }

    /// Lo grabado (o la galería, si se pidió desde la pantalla de la cámara) se abre recién cuando la cámara terminó de cerrarse.
    private func alCerrarLaCamara() {
        if let archivo = grabadoPendiente {
            grabadoPendiente = nil
            temporalSinUsar = archivo
            elegido = ElegidoParaAnalizar(url: archivo)
        } else if abrirLaGaleriaAlCerrar {
            abrirLaGaleriaAlCerrar = false
            eligiendo = true
        }
    }

    private func alCerrarLosDatos() {
        // Si se cerró sin continuar, el archivo temporal no se usó: no dejarlo en disco.
        if let temporal = temporalSinUsar {
            try? FileManager.default.removeItem(at: temporal)
            temporalSinUsar = nil
        }
        porPreparar = preparacionPendiente
        preparacionPendiente = nil
    }

    private func analizar(_ video: Video, como tipo: TipoLevantamiento, rango: ClosedRange<TimeInterval>?, disco: MarcasDeBanca?) async {
        analizandoID = video.id
        defer { analizandoID = nil }
        do {
            try await AnalizarVideoService(context: context).analizar(video, tipo: tipo, rango: rango, disco: disco)
            videoConResultado = video
        } catch {
            mensajeDeError = error.localizedDescription
        }
    }

    private func analizarBanca(_ video: Video, marcas: MarcasDeBanca, rango: ClosedRange<TimeInterval>?) async {
        analizandoID = video.id
        defer { analizandoID = nil }
        do {
            try await AnalizarVideoService(context: context).analizarBanca(video, marcas: marcas, rango: rango)
            videoConResultado = video
        } catch {
            mensajeDeError = error.localizedDescription
        }
    }

    private func guardarPeso(_ peso: Double, de video: Video) {
        do {
            try VideoService(context: context).actualizarPeso(de: video, a: peso)
        } catch {
            mensajeDeError = error.localizedDescription
        }
    }

    private func eliminar(_ video: Video) {
        do {
            try VideoService(context: context).eliminarVideo(video)
        } catch {
            mensajeDeError = error.localizedDescription
        }
    }
}

private struct FilaView: View {
    let fila: FilaDelHistorial
    let enColumna: Bool

    var body: some View {
        Group {
            if enColumna {
                VStack(alignment: .leading, spacing: 8) { datos; veredicto }
            } else {
                HStack(spacing: 10) {
                    datos
                    Spacer(minLength: 8)
                    veredicto
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppTheme.textSecondary)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(fila.estaAnalizado ? "Abre el resultado" : "Elegí el levantamiento para analizarlo")
    }

    private var datos: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(fila.titulo)
                .font(.body.weight(.medium))
                .foregroundStyle(AppTheme.textPrimary)
            Text(detalle)
                .font(.footnote)
                .foregroundStyle(AppTheme.textSecondary)
        }
    }

    private var detalle: String {
        let fecha = fila.fecha.formatted(date: .abbreviated, time: .shortened)
        guard let medidas = fila.medidasTexto else { return fecha }
        return "\(medidas) · \(fecha)"
    }

    private var veredicto: some View {
        let (texto, icono, color) = Self.aspecto(de: fila.veredicto)
        return Label(texto, systemImage: icono)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(color)
    }

    static func aspecto(de veredicto: Veredicto?) -> (String, String, Color) {
        switch veredicto {
        case .valido: return ("Válido", "checkmark.circle", AppTheme.veredictoValido)
        case .nulo: return ("Nulo", "xmark.circle", AppTheme.veredictoNulo)
        case .incompleto: return ("Incompleto", "questionmark.circle", AppTheme.veredictoIncompleto)
        case nil: return ("Sin analizar", "circle.dashed", AppTheme.textSecondary)
        }
    }
}
