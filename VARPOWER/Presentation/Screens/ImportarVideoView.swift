import CoreData
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Video elegido en el selector de fotos, ya copiado a un archivo temporal propio de la app
/// (el archivo que entrega el selector se borra al terminar la carga).
struct VideoSeleccionado: Transferable {
    let url: URL

    nonisolated static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { recibido in
            let extensionArchivo = recibido.file.pathExtension.isEmpty ? "mov" : recibido.file.pathExtension
            let destino = FileManager.default.temporaryDirectory
                .appending(path: "\(UUID().uuidString).\(extensionArchivo)")
            try FileManager.default.copyItem(at: recibido.file, to: destino)
            return VideoSeleccionado(url: destino)
        }
    }
}

/// El video y el levantamiento elegidos, mientras se recorta (y en banca se marca) antes de analizar.
struct AnalisisPorPreparar: Identifiable {
    let id = UUID()
    let video: Video
    let tipo: TipoLevantamiento
}

/// Importar un video desde la galería (paso 2 del roadmap: captura/importación).
/// El selector de fotos del sistema corre fuera de la app, así que no requiere permiso de galería.
struct ImportarVideoView: View {
    let atleta: Atleta
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss

    @FetchRequest private var videos: FetchedResults<Video>
    @State private var seleccion: PhotosPickerItem?
    @State private var importando = false
    @State private var mensajeDeError: String?
    @State private var analizandoID: UUID?
    @State private var videoConResultado: Video?
    /// Elegido en la pantalla de resultado: se abre recién cuando esa pantalla terminó de cerrarse.
    @State private var reanalisisPendiente: AnalisisPorPreparar?
    @State private var videoParaVer: Video?
    @State private var porPreparar: AnalisisPorPreparar?

    init(atleta: Atleta) {
        self.atleta = atleta
        _videos = FetchRequest(
            sortDescriptors: [NSSortDescriptor(keyPath: \Video.fechaCaptura, ascending: false)],
            predicate: NSPredicate(format: "atleta == %@", atleta)
        )
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 20) {
                Text("Importar video")
                    .font(.title.bold())
                    .foregroundColor(AppTheme.accent)

                Text("Elegí de tu galería el video de un levantamiento, de cuerpo entero y de costado. En press de banca grabá con la cámara fija, girada apenas hacia los pies para que se vean los dos discos.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(AppTheme.textSecondary)
                    .padding(.horizontal, 32)

                PhotosPicker(selection: $seleccion, matching: .videos) {
                    Text(importando ? "Importando…" : "Elegir video de la galería")
                        .font(.headline)
                        .foregroundColor(AppTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AppTheme.cardBackground)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(AppTheme.accent, lineWidth: 1.5))
                }
                .disabled(importando)
                .padding(.horizontal, 32)

                if importando {
                    ProgressView().tint(AppTheme.accent)
                }

                listaDeVideos

                Button("Cerrar") { dismiss() }
                    .foregroundColor(AppTheme.accent)
                    .padding(.bottom, 24)
            }
            .padding(.top, 40)
        }
        .fullScreenCover(item: $videoParaVer) { video in
            AnalisisVisualView(video: video)
                .environment(\.managedObjectContext, context)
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
        .fullScreenCover(item: $porPreparar) { pedido in
            PrepararAnalisisView(
                url: VideoService(context: context).urlDelArchivo(de: pedido.video),
                video: pedido.video,
                tipo: pedido.tipo,
                onAnalizar: { rango in
                    Task { await analizar(pedido.video, como: pedido.tipo, rango: rango) }
                },
                onAnalizarBanca: { marcas, rango in
                    Task { await analizarBanca(pedido.video, marcas: marcas, rango: rango) }
                }
            )
        }
        .onChange(of: seleccion) { _, nuevo in
            guard let nuevo else { return }
            Task { await importar(nuevo) }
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

    private var listaDeVideos: some View {
        List {
            if videos.isEmpty {
                Text("Todavía no importaste videos.")
                    .foregroundColor(AppTheme.textSecondary)
                    .listRowBackground(AppTheme.cardBackground)
            }
            ForEach(videos) { video in
                VStack(alignment: .leading, spacing: 4) {
                    Text(video.fechaCaptura.formatted(date: .abbreviated, time: .shortened))
                        .foregroundColor(AppTheme.textPrimary)
                    Text("\(Self.formatearDuracion(video.duracionSegundos)) · \(video.estaAnalizado ? "Analizado" : "Sin analizar")")
                        .font(.caption)
                        .foregroundColor(AppTheme.textSecondary)
                    if analizandoID == video.id {
                        ProgressView().tint(AppTheme.accent)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    } else {
                        HStack(spacing: 24) {
                            if video.intento != nil {
                                Button { videoConResultado = video } label: {
                                    Label("Ver resultado", systemImage: "list.bullet.clipboard")
                                        .frame(minHeight: 44)
                                }
                                .buttonStyle(.borderless)
                            } else if tieneAnalisisGuardado(video) {
                                // Un análisis que no se completó: el visor sirve para ver por qué.
                                Button { videoParaVer = video } label: {
                                    Label("Ver", systemImage: "waveform.path.ecg")
                                        .frame(minHeight: 44)
                                }
                                .buttonStyle(.borderless)
                            }
                            Spacer()
                            Menu {
                                ForEach(TipoLevantamiento.todos, id: \.self) { tipo in
                                    Button(tipo.nombre) { porPreparar = AnalisisPorPreparar(video: video, tipo: tipo) }
                                }
                            } label: {
                                Text(video.estaAnalizado ? "Re-analizar" : "Analizar")
                                    .frame(minHeight: 44)
                            }
                            .disabled(analizandoID != nil)
                        }
                        .foregroundColor(AppTheme.accent)
                    }
                }
                .listRowBackground(AppTheme.cardBackground)
            }
            .onDelete(perform: eliminar)
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: - Acciones

    private func importar(_ item: PhotosPickerItem) async {
        importando = true
        defer {
            importando = false
            seleccion = nil
        }
        do {
            guard let elegido = try await item.loadTransferable(type: VideoSeleccionado.self) else {
                mensajeDeError = VideoError.videoInvalido.localizedDescription
                return
            }
            do {
                try await VideoService(context: context).importarVideo(desde: elegido.url, de: atleta, moverArchivo: true)
            } catch {
                // Si falló antes de mover el archivo, no dejar el temporal en disco.
                try? FileManager.default.removeItem(at: elegido.url)
                throw error
            }
        } catch {
            mensajeDeError = error.localizedDescription
        }
    }

    private func tieneAnalisisGuardado(_ video: Video) -> Bool {
        AlmacenDePoses(directorio: VideoService.directorioPorDefecto).existe(para: video.id)
            || AlmacenDeBanca(directorio: VideoService.directorioPorDefecto).existe(para: video.id)
    }

    private func analizar(_ video: Video, como tipo: TipoLevantamiento, rango: ClosedRange<TimeInterval>?) async {
        analizandoID = video.id
        defer { analizandoID = nil }
        do {
            try await AnalizarVideoService(context: context).analizar(video, tipo: tipo, rango: rango)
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

    private func eliminar(en posiciones: IndexSet) {
        let servicio = VideoService(context: context)
        for posicion in posiciones {
            do {
                try servicio.eliminarVideo(videos[posicion])
            } catch {
                mensajeDeError = error.localizedDescription
            }
        }
    }

    static func formatearDuracion(_ segundos: Double) -> String {
        let total = Int(segundos.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
