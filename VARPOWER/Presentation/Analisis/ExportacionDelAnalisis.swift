import AVFoundation
import CoreImage
import Observation
import SwiftUI

// MARK: - Qué se exporta

/// Dónde y de qué tamaño queda la tarjeta del gráfico en el video exportado: como la dejó el usuario en el visor,
/// pero medido respecto del video (no de la pantalla) para que se vea igual en cualquier tamaño.
struct DisposicionDelGrafico: Equatable {
    /// Centro de la tarjeta como fracción del ancho y del alto del video (0...1).
    var centro = CGPoint(x: 0.5, y: 0.2)
    /// Ancho de la tarjeta como fracción del ancho del video.
    var anchoRelativo: CGFloat = 0.8
    /// Tamaño natural de la tarjeta (el que tiene en el visor), del que se toma la proporción.
    var tamañoNatural = CGSize(width: 300, height: 188)
    /// Alto del gráfico dentro de la tarjeta.
    var alturaDelGrafico: CGFloat = 150
}

/// El análisis guardado de un video, listo para dibujarse: con la pose (sentadilla y peso muerto) o con los recuadros (banca).
enum FuenteDelAnalisis {
    case pose(ModeloDeAnalisisVisual)
    case banca(ModeloDeBancaVisual)

    var grafico: any DatosDelGrafico {
        switch self {
        case .pose(let modelo): return modelo
        case .banca(let modelo): return modelo
        }
    }

    /// Carga lo guardado de un video. nil si no tiene análisis guardado.
    /// - Parameter tipo: El levantamiento con el que leer la pose; nil = el del intento guardado.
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

// MARK: - La capa que se pega sobre cada cuadro

/// Todo lo que se dibuja sobre el video exportado: lo mismo que se ve en el visor (esqueleto, ángulos, barra, velocidad)
/// más la tarjeta del gráfico. Mide `tamaño` puntos; al renderizarla se le da la escala para llegar a los píxeles del video.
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
            Color.clear.frame(height: 24)   // el lugar del asa, que en el video no se ve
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

/// Dibuja la capa de un instante. Lo llama el exportador desde un hilo de fondo: SwiftUI solo se puede usar en el principal,
/// así que acá se salta a él. Por eso el exportador espera sin bloquear el hilo principal.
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

// MARK: - El exportador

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
    /// Ancho de referencia (en puntos) con el que se dibuja la capa; se escala a los píxeles reales del video.
    private static let anchoDeReferencia: CGFloat = 402

    /// Genera un video nuevo con el análisis dibujado encima, solo con el tramo que se analizó.
    /// - Parameter progreso: De 0 a 1.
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

        // El tramo que se analizó; sin recorte, el video entero.
        let fragmento = FragmentoDeVideo(rango: fuente.grafico.rango, duracionDelVideo: duracion.seconds)
        let tramo = CMTimeRange(
            start: CMTime(seconds: fragmento.inicio, preferredTimescale: 600),
            duration: CMTime(seconds: fragmento.duracion, preferredTimescale: 600)
        )

        let puntos = CGSize(width: anchoDeReferencia, height: anchoDeReferencia * tamañoDelVideo.height / tamañoDelVideo.width)
        let escalaDePixeles = tamañoDelVideo.width / anchoDeReferencia
        let aspecto = tamañoDelVideo.width / tamañoDelVideo.height
        // Los ángulos se calculan una vez; hacerlo en cada cuadro sería lentísimo.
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

    /// Lo que se hace con cada cuadro: se le pega la capa encima. Está en una función `nonisolated` porque AVFoundation
    /// la llama desde sus propios hilos.
    private nonisolated static func manejador(_ renderizador: RenderizadorDeCapa) -> @Sendable (AVAsynchronousCIImageFilteringRequest) -> Void {
        { pedido in
            let fondo = pedido.sourceImage
            guard let imagen = renderizador.imagen(en: pedido.compositionTime.seconds) else {
                pedido.finish(with: fondo, context: nil)
                return
            }
            var capa = CIImage(cgImage: imagen)
            // La capa se dibujó con el mismo tamaño que el video, salvo por el redondeo: se ajusta.
            if capa.extent.width > 0, capa.extent.height > 0 {
                capa = capa.transformed(by: CGAffineTransform(scaleX: fondo.extent.width / capa.extent.width, y: fondo.extent.height / capa.extent.height))
                    .transformed(by: CGAffineTransform(translationX: fondo.extent.minX, y: fondo.extent.minY))
            }
            pedido.finish(with: capa.composited(over: fondo).cropped(to: fondo.extent), context: nil)
        }
    }
}

// MARK: - Estado para la pantalla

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
                // Cancelar la sesión de AVFoundation no siempre llega como CancellationError.
                if !Task.isCancelled { self.error = (error as? ErrorDeExportacion)?.localizedDescription ?? ErrorDeExportacion.noSePudo.localizedDescription }
            }
        }
    }

    func cancelar() {
        tarea?.cancel()
        estado = .inactivo
    }
}

// MARK: - Pantalla: progreso y hoja de compartir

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
    /// Muestra el progreso de la exportación, la hoja de compartir cuando el video está listo y los errores.
    func exportacionDelAnalisis(_ modelo: ModeloDeExportacion) -> some View {
        modifier(PresentadorDeExportacion(modelo: modelo))
    }
}
