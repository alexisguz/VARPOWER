import AVFoundation
import SwiftUI

struct MarcarBancaView: View {
    let url: URL
    let duracion: TimeInterval
    let tipo: TipoLevantamiento
    let rango: ClosedRange<TimeInterval>?
    let onAnalizar: (MarcasDeBanca?) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var tiempo: TimeInterval
    @State private var cuadro: UIImage?
    @State private var marcado: MarcadoDeBanca
    @State private var arrastre: (desde: CGPoint, hasta: CGPoint)?
    @State private var noSePudoLeer = false

    init(url: URL, duracion: TimeInterval, tipo: TipoLevantamiento = .pressBanca, rango: ClosedRange<TimeInterval>? = nil, onAnalizar: @escaping (MarcasDeBanca?) -> Void) {
        self.url = url
        self.duracion = duracion
        self.tipo = tipo
        self.rango = rango
        self.onAnalizar = onAnalizar
        _tiempo = State(initialValue: rango?.lowerBound ?? 0)
        _marcado = State(initialValue: .para(tipo))
    }

    private var tiemposParaMarcar: ClosedRange<TimeInterval> {
        let desde = rango?.lowerBound ?? 0
        let hasta = min(rango?.upperBound ?? duracion, duracion)
        return desde...max(hasta - 0.1, desde + 0.1)
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 12) {
                EncabezadoDePantalla(titulo: tipo == .pressBanca ? "Marcar press de banca" : "Marcar el disco · \(tipo.nombre)", accion: "Cancelar") { dismiss() }
                instrucciones
                imagen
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

    private var instrucciones: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let paso = marcado.paso {
                HStack(spacing: 8) {
                    Group {
                        if paso.esCircular {
                            Circle().strokeBorder(Self.color(paso), lineWidth: 3).frame(width: 16, height: 16)
                        } else {
                            RoundedRectangle(cornerRadius: 3).strokeBorder(Self.color(paso), lineWidth: 3).frame(width: 20, height: 14)
                        }
                    }
                    .accessibilityHidden(true)
                    Text(marcado.pasos.count > 1
                         ? "\(marcado.numeroDelPaso ?? 1) de \(marcado.pasos.count) · \(paso.titulo)"
                         : paso.titulo)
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
                Text(marcado.sinDisco
                     ? "Se analiza sin el recorrido de la barra ni la velocidad. Si querés incluirlos, tocá Volver a marcar."
                     : "Revisá que cada marca esté en su lugar. Si no, tocá Volver a marcar.")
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
                        if paso.esCircular {
                            Self.dibujarCirculo(rectangulo, color: Self.color(paso), en: &contexto)
                        } else {
                            contexto.stroke(Path(rectangulo), with: .color(Self.color(paso)), lineWidth: 2)
                        }
                    }
                    if let arrastre, let paso = marcado.paso {
                        if paso.esCircular {
                            let caja = GeometriaDeMarcado.cajaCircular(centro: arrastre.desde, borde: arrastre.hasta, en: video)
                            Self.dibujarCirculo(GeometriaDeMarcado.rectangulo(caja, en: video), color: Self.color(paso), enCurso: true, en: &contexto)
                        } else {
                            let caja = GeometriaDeMarcado.caja(desde: arrastre.desde, hasta: arrastre.hasta, en: video)
                            contexto.stroke(Path(GeometriaDeMarcado.rectangulo(caja, en: video)), with: .color(Self.color(paso)), style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                        }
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
                        guard cuadro != nil, let paso = marcado.paso else { return }
                        marcado.marcar(paso.esCircular
                            ? GeometriaDeMarcado.cajaCircular(centro: valor.startLocation, borde: valor.location, en: video)
                            : GeometriaDeMarcado.caja(desde: valor.startLocation, hasta: valor.location, en: video))
                        arrastre = nil
                    }
            )
        }
    }

    private var selectorDeCuadro: some View {
        VStack(spacing: 2) {
            Text(textoDelSelector)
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

    private var textoDelSelector: String {
        switch tipo {
        case .pressBanca: return "Primero elegí un momento anterior a la bajada, con la barra arriba y la cadera apoyada."
        case .sentadilla: return "Primero elegí un momento anterior a la bajada, con el disco bien a la vista."
        case .pesoMuerto: return "Primero elegí un momento anterior al despegue, con la barra quieta en el piso."
        }
    }

    private var botones: some View {
        VStack(spacing: 10) {
            PrimaryButton(title: "Analizar") {
                guard marcado.terminado else { return }
                onAnalizar(marcado.marcas(enElSegundo: tiempo))
                dismiss()
            }
            .opacity(marcado.terminado ? 1 : 0)
            .disabled(!marcado.terminado)
            HStack {
                if marcado.empezado {
                    SecondaryTextButton(title: "Volver a marcar") { marcado.reiniciar() }
                }
                Spacer()
                if marcado.puedeOmitir {
                    SecondaryTextButton(title: marcado.paso == .discoCercano ? "Omitir (sin recorrido ni velocidad)" : "No se ve (omitir)") { marcado.omitir() }
                }
            }
            .frame(minHeight: 44)
        }
    }

    static func color(_ paso: PasoDeMarcado) -> Color {
        switch paso {
        case .discoCercano: return .green
        case .discoLejano: return .cyan
        case .cadera: return .orange
        }
    }

    private static func dibujarCirculo(_ recuadro: CGRect, color: Color, enCurso: Bool = false, en contexto: inout GraphicsContext) {
        let estilo = enCurso ? StrokeStyle(lineWidth: 2, dash: [5, 3]) : StrokeStyle(lineWidth: 2)
        contexto.stroke(Path(ellipseIn: recuadro), with: .color(color), style: estilo)
        let centro = CGPoint(x: recuadro.midX, y: recuadro.midY)
        contexto.fill(Path(ellipseIn: CGRect(x: centro.x - 2.5, y: centro.y - 2.5, width: 5, height: 5)), with: .color(color))
    }

    private func cargarCuadro() async {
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
