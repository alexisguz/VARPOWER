import AVFoundation
import SwiftUI

/// El atleta elige un cuadro anterior a la bajada y marca sobre él los discos y la cadera.
struct MarcarBancaView: View {
    let url: URL
    let duracion: TimeInterval
    /// El recorte elegido: el cuadro para marcar se elige dentro de él. nil = todo el video.
    let rango: ClosedRange<TimeInterval>?
    let onAnalizar: (MarcasDeBanca) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var tiempo: TimeInterval
    @State private var cuadro: UIImage?
    @State private var marcado = MarcadoDeBanca()
    @State private var arrastre: (desde: CGPoint, hasta: CGPoint)?
    @State private var noSePudoLeer = false

    init(url: URL, duracion: TimeInterval, rango: ClosedRange<TimeInterval>? = nil, onAnalizar: @escaping (MarcasDeBanca) -> Void) {
        self.url = url
        self.duracion = duracion
        self.rango = rango
        self.onAnalizar = onAnalizar
        _tiempo = State(initialValue: rango?.lowerBound ?? 0)
    }

    private var tiemposParaMarcar: ClosedRange<TimeInterval> {
        let desde = rango?.lowerBound ?? 0
        let hasta = min(rango?.upperBound ?? duracion, duracion)
        // Un poco antes del final: desde el último cuadro no queda nada que seguir.
        return desde...max(hasta - 0.1, desde + 0.1)
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 12) {
                EncabezadoDePantalla(titulo: "Marcar press de banca", accion: "Cancelar") { dismiss() }
                instrucciones
                imagen
                // Las dos zonas de abajo ocupan SIEMPRE el mismo lugar (se ocultan, no se quitan): si cambiaran de
                // alto, la imagen se movería o cambiaría de tamaño justo mientras se está marcando.
                selectorDeCuadro
                    .opacity(marcado.empezado ? 0 : 1)
                    .disabled(marcado.empezado)
                botones
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
        }
        .task(id: tiempo) { await cargarCuadro() }
    }

    // MARK: - Partes

    private var instrucciones: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let paso = marcado.paso {
                HStack(spacing: 8) {
                    // El color del recuadro va con su nombre: no hay que distinguirlo solo por el color.
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(Self.color(paso), lineWidth: 3)
                        .frame(width: 20, height: 14)
                        .accessibilityHidden(true)
                    Text("\(paso.rawValue + 1) de \(PasoDeMarcado.allCases.count) · \(paso.titulo)")
                        .font(.headline)
                        .foregroundStyle(AppTheme.textPrimary)
                }
                Text(paso.instrucciones)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textSecondary)
            } else {
                Text("Listo para analizar")
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)
                Text("Revisá que cada recuadro esté en su lugar. Si no, tocá Volver a marcar.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
    }

    private var imagen: some View {
        GeometryReader { geo in
            let video = Esqueleto.rectaDelVideo(tamaño: cuadro?.size ?? .zero, en: CGRect(origin: .zero, size: geo.size))
            ZStack {
                if let cuadro {
                    Image(uiImage: cuadro)
                        .resizable()
                        .frame(width: video.width, height: video.height)
                        .position(x: video.midX, y: video.midY)
                } else if noSePudoLeer {
                    Text("No se pudo leer ese cuadro del video.")
                        .foregroundStyle(AppTheme.textSecondary)
                } else {
                    ProgressView().tint(AppTheme.accent)
                }
                Canvas { contexto, _ in
                    for (paso, caja) in marcado.cajas {
                        let rectangulo = GeometriaDeMarcado.rectangulo(caja, en: video)
                        contexto.stroke(Path(rectangulo), with: .color(Self.color(paso)), lineWidth: 2)
                    }
                    if let arrastre, let paso = marcado.paso {
                        let caja = GeometriaDeMarcado.caja(desde: arrastre.desde, hasta: arrastre.hasta, en: video)
                        contexto.stroke(Path(GeometriaDeMarcado.rectangulo(caja, en: video)), with: .color(Self.color(paso)), style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { valor in
                        guard cuadro != nil, !marcado.terminado else { return }
                        arrastre = (valor.startLocation, valor.location)
                    }
                    .onEnded { valor in
                        guard cuadro != nil else { return }
                        marcado.marcar(GeometriaDeMarcado.caja(desde: valor.startLocation, hasta: valor.location, en: video))
                        arrastre = nil
                    }
            )
        }
    }

    private var selectorDeCuadro: some View {
        VStack(spacing: 2) {
            Text("Primero elegí un momento anterior a la bajada, con la barra arriba y la cadera apoyada.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Slider(value: $tiempo, in: tiemposParaMarcar)
                    .tint(AppTheme.accent)
                    .accessibilityLabel("Momento del video")
                    .accessibilityValue(String(format: "%.1f segundos", tiempo))
                Text(String(format: "%.1f s", tiempo))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(AppTheme.textPrimary)
            }
        }
    }

    private var botones: some View {
        VStack(spacing: 10) {
            PrimaryButton(title: "Analizar") {
                guard let marcas = marcado.marcas(enElSegundo: tiempo) else { return }
                onAnalizar(marcas)
                dismiss()
            }
            .opacity(marcado.terminado ? 1 : 0)
            .disabled(!marcado.terminado)
            HStack {
                if marcado.empezado {
                    SecondaryTextButton(title: "Volver a marcar") { marcado.reiniciar() }
                }
                Spacer()
                if marcado.paso?.sePuedeOmitir == true {
                    SecondaryTextButton(title: "No se ve (omitir)") { marcado.omitir() }
                }
            }
            .frame(minHeight: 44)
        }
    }

    // MARK: - Datos

    static func color(_ paso: PasoDeMarcado) -> Color {
        switch paso {
        case .discoCercano: return .green
        case .discoLejano: return .cyan
        case .cadera: return .orange
        }
    }

    private func cargarCuadro() async {
        // Mientras se arrastra el selector llegan muchos valores: se espera a que se quede quieto un instante.
        try? await Task.sleep(for: .milliseconds(80))
        guard !Task.isCancelled else { return }
        let generador = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generador.appliesPreferredTrackTransform = true
        generador.requestedTimeToleranceBefore = .zero
        generador.requestedTimeToleranceAfter = .zero
        do {
            let (imagen, _) = try await generador.image(at: CMTime(seconds: tiempo, preferredTimescale: 600))
            guard !Task.isCancelled else { return }
            cuadro = UIImage(cgImage: imagen)
            noSePudoLeer = false
        } catch {
            guard !Task.isCancelled else { return }
            cuadro = nil
            noSePudoLeer = true
        }
    }
}
