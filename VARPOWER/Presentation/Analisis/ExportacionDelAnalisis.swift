import AVFoundation
import CoreImage
import Observation
import SwiftUI

struct DisposicionDelGrafico: Equatable {
    var centro = CGPoint(x: 0.5, y: 0.2)
    var anchoRelativo: CGFloat = 0.8
    var tamañoNatural = CGSize(width: 300, height: 188)
    var alturaDelGrafico: CGFloat = 150
}

enum FuenteDelAnalisis {
    case pose(ModeloDeAnalisisVisual)
    case banca(ModeloDeBancaVisual)

    var grafico: any DatosDelGrafico {
        switch self {
        case .pose(let modelo): return modelo
        case .banca(let modelo): return modelo
        }
    }

    static func cargar(video: Video, directorio: URL, tipo: TipoLevantamiento? = nil) -> FuenteDelAnalisis? {
        if let banca = AlmacenDeBanca(directorio: directorio).cargar(para: video.id) {
            return .banca(ModeloDeBancaVisual(seguimiento: banca.seguimiento, duracionDelVideo: video.duracionSegundos, rango: banca.rango))
        }
        let almacen = AlmacenDePoses(directorio: directorio)
        guard let guardado = almacen.cargar(para: video.id) else { return nil }
        let elegido = tipo ?? video.intento.flatMap { TipoLevantamiento(rawValue: $0.tipoLevantamiento) } ?? .sentadilla
        let disco = AlmacenDeBanca.deDisco(directorio: directorio).cargar(para: video.id)?.seguimiento
        return .pose(ModeloDeAnalisisVisual(extraccion: guardado, tipo: elegido, duracionDelVideo: video.duracionSegundos, rango: almacen.cargarRango(para: video.id), seguimientoDelDisco: disco))
    }
}

struct CapaDeExportacion: View {
    let tiempo: TimeInterval
    let tamaño: CGSize
    let tamañoDelVideo: CGSize
    let fuente: FuenteDelAnalisis
    let angulos: SerieDeAngulos
    let disposicion: DisposicionDelGrafico
    let duracionDelVideo: TimeInterval

    var body: some View {
        ZStack(alignment: .topLeading) {
            switch fuente {
            case .pose(let modelo):
                CapaDelEsqueleto(tiempo: tiempo, tamañoDelVideo: tamañoDelVideo, modelo: modelo, angulos: angulos, margenInferior: 24)
            case .banca(let modelo):
                CapaDeMarcas(tiempo: tiempo, tamañoDelVideo: tamañoDelVideo, modelo: modelo, margenInferior: 24)
            }
            tarjeta
        }
        .frame(width: tamaño.width, height: tamaño.height)
    }

    private var tarjeta: some View {
        let natural = disposicion.tamañoNatural
        let ancho = natural.width
        let escala = disposicion.anchoRelativo * tamaño.width / max(ancho, 1)
        return VStack(spacing: 6) {
            Color.clear.frame(height: 24)
            GraficoDeAnalisis(modelo: fuente.grafico, tiempo: tiempo, duracionDelVideo: duracionDelVideo, alMover: { _ in }, opacidadDelFondo: 0.35)
                .frame(width: ancho - 16, height: disposicion.alturaDelGrafico)
        }
        .padding(.bottom, 8)
        .frame(width: ancho, height: natural.height)
        .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.18), lineWidth: 1))
        .scaleEffect(escala)
        .position(x: disposicion.centro.x * tamaño.width, y: disposicion.centro.y * tamaño.height)
    }
}

nonisolated final class RenderizadorDeCapa: @unchecked Sendable {
    private let dibujar: @MainActor (TimeInterval) -> CGImage?

    init(dibujar: @escaping @MainActor (TimeInterval) -> CGImage?) {
        self.dibujar = dibujar
    }

    func imagen(en tiempo: TimeInterval) -> CGImage? {
        let dibujar = self.dibujar
        return DispatchQueue.main.sync { MainActor.assumeIsolated { dibujar(tiempo) } }
    }
}

enum ErrorDeExportacion: LocalizedError {
    case sinAnalisis
    case sinVideo
    case noSePudo

    var errorDescription: String? {
        switch self {
        case .sinAnalisis: return "Este video no tiene un análisis guardado para exportar."
        case .sinVideo: return "No se pudo leer el video."
        case .noSePudo: return "No se pudo generar el video. Probá de nuevo."
        }
    }
}

enum ExportadorDeVideo {
    private static let anchoDeReferencia: CGFloat = 402

    static func exportar(
        url: URL,
        fuente: FuenteDelAnalisis,
        disposicion: DisposicionDelGrafico,
        progreso: @escaping @MainActor (Double) -> Void
    ) async throws -> URL {
        let asset = AVURLAsset(url: url)
        guard let pista = try await asset.loadTracks(withMediaType: .video).first else { throw ErrorDeExportacion.sinVideo }
        let natural = try await pista.load(.naturalSize)
        let girado = natural.applying(try await pista.load(.preferredTransform))
        let tamañoDelVideo = CGSize(width: abs(girado.width), height: abs(girado.height))
        let duracion = try await asset.load(.duration)
        guard tamañoDelVideo.width > 0, tamañoDelVideo.height > 0, duracion.seconds > 0 else { throw ErrorDeExportacion.sinVideo }

        let fragmento = FragmentoDeVideo(rango: fuente.grafico.rango, duracionDelVideo: duracion.seconds)
        let tramo = CMTimeRange(
            start: CMTime(seconds: fragmento.inicio, preferredTimescale: 600),
            duration: CMTime(seconds: fragmento.duracion, preferredTimescale: 600)
        )

        let puntos = CGSize(width: anchoDeReferencia, height: anchoDeReferencia * tamañoDelVideo.height / tamañoDelVideo.width)
        let escalaDePixeles = tamañoDelVideo.width / anchoDeReferencia
        let aspecto = tamañoDelVideo.width / tamañoDelVideo.height
        let angulos: SerieDeAngulos
        if case .pose(let modelo) = fuente { angulos = modelo.angulos(aspecto: aspecto) } else { angulos = .vacia }

        let renderizador = RenderizadorDeCapa { tiempo in
            let capa = CapaDeExportacion(
                tiempo: tiempo, tamaño: puntos, tamañoDelVideo: tamañoDelVideo, fuente: fuente,
                angulos: angulos, disposicion: disposicion, duracionDelVideo: duracion.seconds
            )
            let generador = ImageRenderer(content: capa)
            generador.scale = escalaDePixeles
            generador.isOpaque = false
            return generador.cgImage
        }

        let composicion = try await AVMutableVideoComposition.videoComposition(with: asset, applyingCIFiltersWithHandler: manejador(renderizador))

        guard let sesion = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else { throw ErrorDeExportacion.noSePudo }
        sesion.videoComposition = composicion
        sesion.timeRange = tramo

        let destino = FileManager.default.temporaryDirectory.appendingPathComponent("VARPOWER-analisis-\(UUID().uuidString.prefix(8)).mp4")
        let avance = Task {
            for await estado in sesion.states(updateInterval: 0.25) {
                if case .exporting(let parcial) = estado { await progreso(parcial.fractionCompleted) }
            }
        }
        defer { avance.cancel() }
        try await withTaskCancellationHandler {
            try await sesion.export(to: destino, as: .mp4)
        } onCancel: {
            sesion.cancelExport()
        }
        return destino
    }

    private nonisolated static func manejador(_ renderizador: RenderizadorDeCapa) -> @Sendable (AVAsynchronousCIImageFilteringRequest) -> Void {
        { pedido in
            let fondo = pedido.sourceImage
            guard let imagen = renderizador.imagen(en: pedido.compositionTime.seconds) else {
                pedido.finish(with: fondo, context: nil)
                return
            }
            var capa = CIImage(cgImage: imagen)
            if capa.extent.width > 0, capa.extent.height > 0 {
                capa = capa.transformed(by: CGAffineTransform(scaleX: fondo.extent.width / capa.extent.width, y: fondo.extent.height / capa.extent.height))
                    .transformed(by: CGAffineTransform(translationX: fondo.extent.minX, y: fondo.extent.minY))
            }
            pedido.finish(with: capa.composited(over: fondo).cropped(to: fondo.extent), context: nil)
        }
    }
}

struct VideoParaCompartir: Identifiable {
    let id = UUID()
    let url: URL
}

@Observable
final class ModeloDeExportacion {
    enum Estado: Equatable {
        case inactivo
        case generando(Double)
    }

    private(set) var estado = Estado.inactivo
    var paraCompartir: VideoParaCompartir?
    var error: String?
    @ObservationIgnored private var tarea: Task<Void, Never>?

    var estaGenerando: Bool { if case .generando = estado { return true } else { return false } }

    func exportar(video: Video, directorio: URL, url: URL, fuente: FuenteDelAnalisis?, disposicion: DisposicionDelGrafico = DisposicionDelGrafico()) {
        guard !estaGenerando else { return }
        guard let fuente = fuente ?? FuenteDelAnalisis.cargar(video: video, directorio: directorio) else {
            error = ErrorDeExportacion.sinAnalisis.localizedDescription
            return
        }
        estado = .generando(0)
        tarea = Task {
            do {
                let resultado = try await ExportadorDeVideo.exportar(url: url, fuente: fuente, disposicion: disposicion) { [weak self] avance in
                    self?.estado = .generando(avance)
                }
                estado = .inactivo
                paraCompartir = VideoParaCompartir(url: resultado)
            } catch is CancellationError {
                estado = .inactivo
            } catch {
                estado = .inactivo
                if !Task.isCancelled { self.error = (error as? ErrorDeExportacion)?.localizedDescription ?? ErrorDeExportacion.noSePudo.localizedDescription }
            }
        }
    }

    func cancelar() {
        tarea?.cancel()
        estado = .inactivo
    }
}

private struct HojaParaCompartir: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controlador: UIActivityViewController, context: Context) {}
}

private struct PresentadorDeExportacion: ViewModifier {
    @Bindable var modelo: ModeloDeExportacion

    func body(content: Content) -> some View {
        content
            .overlay {
                if case .generando(let avance) = modelo.estado {
                    ZStack {
                        Color.black.opacity(0.6).ignoresSafeArea()
                        VStack(spacing: 14) {
                            Text("Generando el video…")
                                .font(.headline)
                            ProgressView(value: avance)
                                .tint(AppTheme.accent)
                                .frame(width: 220)
                            Text("\(Int(avance * 100)) %")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(AppTheme.textSecondary)
                            Button("Cancelar") { modelo.cancelar() }
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .foregroundStyle(AppTheme.textPrimary)
                        .padding(24)
                        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .accessibilityElement(children: .contain)
                }
            }
            .sheet(item: $modelo.paraCompartir) { video in
                HojaParaCompartir(url: video.url)
                    .presentationDetents([.medium, .large])
            }
            .alert("No se pudo exportar", isPresented: Binding(get: { modelo.error != nil }, set: { if !$0 { modelo.error = nil } })) {
                Button("Aceptar", role: .cancel) {}
            } message: {
                Text(modelo.error ?? "")
            }
    }
}

extension View {
    func exportacionDelAnalisis(_ modelo: ModeloDeExportacion) -> some View {
        modifier(PresentadorDeExportacion(modelo: modelo))
    }
}
