import CoreData
import SwiftUI

/// El resultado de un análisis, pensado para el atleta: si fue válido, por qué y qué corregir.
/// Los números y la curva quedan en el visor (`AnalisisVisualView`).
struct ResultadoView: View {
    let video: Video
    /// Se cierra esta pantalla y se analiza el video de nuevo con ese levantamiento.
    let onVolverAAnalizar: (TipoLevantamiento) -> Void

    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    @State private var modelo: ModeloDeResultado?
    @State private var videoDelResultado = VideoDelResultado.noHay
    @State private var visor: PedidoDeVisor?
    @State private var eligiendoLevantamiento = false
    @State private var cargado = false
    @State private var exportacion = ModeloDeExportacion()

    private struct PedidoDeVisor: Identifiable {
        let id = UUID()
        let momento: TimeInterval?
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                encabezado
                if let modelo {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            contenido(modelo)
                            // Con texto muy grande los botones no pueden quedar fijos: taparían el resultado.
                            if tamañoDeTexto.isAccessibilitySize { acciones(modelo) }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if !tamañoDeTexto.isAccessibilitySize {
                            acciones(modelo)
                                .padding(.horizontal, 16)
                                .padding(.top, 12)
                                .padding(.bottom, 4)
                                .background(AppTheme.background)
                                .overlay(alignment: .top) { Divider().overlay(AppTheme.textSecondary.opacity(0.3)) }
                        }
                    }
                } else {
                    Spacer()
                    if cargado {
                        Text("Este video no tiene un resultado guardado.")
                            .font(.headline)
                            .foregroundStyle(AppTheme.textPrimary)
                    }
                    Spacer()
                }
            }
        }
        .task { cargar() }
        .exportacionDelAnalisis(exportacion)
        .fullScreenCover(item: $visor) { pedido in
            AnalisisVisualView(video: video, momentoInicial: pedido.momento)
                .environment(\.managedObjectContext, context)
        }
        .confirmationDialog("¿Qué levantamiento es?", isPresented: $eligiendoLevantamiento, titleVisibility: .visible) {
            ForEach(TipoLevantamiento.todos, id: \.self) { tipo in
                Button(tipo.nombre) {
                    onVolverAAnalizar(tipo)
                    dismiss()
                }
            }
        }
    }

    // MARK: - Partes

    private var encabezado: some View {
        HStack {
            Text("Resultado")
                .font(.headline)
                .foregroundStyle(AppTheme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if videoDelResultado.hayAlgoParaVer {
                Button { exportar() } label: {
                    Image(systemName: "square.and.arrow.up")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(AppTheme.textPrimary)
                .accessibilityLabel("Exportar el video con el análisis")
            }
            Button { dismiss() } label: {
                Text("Cerrar")
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .foregroundStyle(AppTheme.textPrimary)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func contenido(_ modelo: ModeloDeResultado) -> some View {
        portada(modelo)
        filaDeMetricas(modelo)

        if let explicacion = modelo.explicacion {
            Text(explicacion)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textPrimary)
        }
        if !modelo.avisos.isEmpty {
            tarjetaDeAvisos(modelo.avisos)
        }

        if !modelo.faltas.isEmpty {
            titulo("Qué falló (\(modelo.faltas.count))")
            ForEach(modelo.faltas) { tarjetaDeFalta($0) }
        }
        if !modelo.sinEvaluar.isEmpty {
            titulo("Sin evaluar (\(modelo.sinEvaluar.count))")
            ForEach(modelo.sinEvaluar, id: \.self) { tarjetaSinEvaluar($0) }
        }
        if !modelo.cumplidas.isEmpty {
            titulo("Reglas cumplidas (\(modelo.cumplidas.count))")
            listaDeCumplidas(modelo.cumplidas)
        }

        ForEach(modelo.notas, id: \.self) { nota($0) }
        if modelo.sinDetalle {
            nota("Este análisis es de una versión anterior de la app. Volvé a analizar para ver el detalle.")
        }
        if videoDelResultado == .noCoincide {
            nota("El análisis guardado del video no coincide con este resultado: puede ser de un intento posterior que no se completó. Para verlos juntos, volvé a analizar.")
        }
    }

    /// La portada: un cuadro del video (que abre el análisis) con el veredicto encima.
    private func portada(_ modelo: ModeloDeResultado) -> some View {
        let hayVideo = videoDelResultado.hayAlgoParaVer
        let colorDelVeredicto = color(modelo.veredicto)
        return VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                MiniaturaDelVideo(url: VideoService(context: context).urlDelArchivo(de: video), instante: min(max(video.duracionSegundos / 2, 0), 3))
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipped()
                    .overlay(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom))
                if hayVideo {
                    Image(systemName: "play.fill")
                        .font(.title2)
                        .foregroundStyle(AppTheme.textPrimary)
                        .frame(width: 64, height: 64)
                        .background(.ultraThinMaterial, in: Circle())
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityHidden(true)
                }
                HStack(spacing: 8) {
                    Image(systemName: modelo.nombreDelIcono)
                        .font(.title3.weight(.semibold))
                        .accessibilityHidden(true)
                    Text(modelo.titulo)
                        .font(.title3.weight(.bold))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(colorDelVeredicto, in: Capsule())
                .padding(12)
            }
            .frame(height: 220)
            .contentShape(Rectangle())
            .onTapGesture { if hayVideo { ejecutar(.verVideo) } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(modelo.titulo). \(modelo.tipo.nombre)")
            .accessibilityHint(hayVideo ? "Abre el video con el análisis" : "")
            .accessibilityAddTraits(hayVideo ? .isButton : [])

            HStack {
                Text(modelo.tipo.nombre)
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)
                Spacer()
                Text(modelo.fecha.formatted(.dateTime.day().month(.abbreviated).year()))
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textSecondary)
            }
            .padding(14)
            .accessibilityElement(children: .combine)
        }
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(colorDelVeredicto.opacity(0.7), lineWidth: 1.5))
    }

    /// Peso, velocidad y duración de la subida, de un vistazo (como en la app de referencia).
    @ViewBuilder
    private func filaDeMetricas(_ modelo: ModeloDeResultado) -> some View {
        let peso = video.pesoEnKilos
        if peso != nil || modelo.velocidad != nil {
            HStack(spacing: 0) {
                if let peso {
                    MetricaDelResultado(valor: Self.numero(peso, decimales: peso == peso.rounded() ? 0 : 1), unidad: "kg", rotulo: "Peso")
                }
                if let velocidad = modelo.velocidad {
                    if peso != nil { Divider().frame(height: 32).overlay(AppTheme.textSecondary.opacity(0.3)) }
                    MetricaDelResultado(valor: Self.numero(velocidad.mediaConcentrica, decimales: 2), unidad: "m/s", rotulo: "Media")
                    if let pico = velocidad.pico {
                        Divider().frame(height: 32).overlay(AppTheme.textSecondary.opacity(0.3))
                        MetricaDelResultado(valor: Self.numero(pico, decimales: 2), unidad: "m/s", rotulo: "Pico")
                    }
                    if let duracion = velocidad.duracionConcentrica {
                        Divider().frame(height: 32).overlay(AppTheme.textSecondary.opacity(0.3))
                        MetricaDelResultado(valor: Self.numero(duracion, decimales: 2), unidad: "s", rotulo: "Subida")
                    }
                }
            }
            .padding(.vertical, 14)
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private static func numero(_ valor: Double, decimales: Int) -> String {
        String(format: "%.\(decimales)f", valor).replacingOccurrences(of: ".", with: ",")
    }

    private func tarjetaDelVeredicto(_ modelo: ModeloDeResultado) -> some View {
        HStack(spacing: 12) {
            Image(systemName: modelo.nombreDelIcono)
                .font(.title)
                .foregroundStyle(color(modelo.veredicto))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(modelo.titulo)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                Text("\(modelo.tipo.nombre) · \(modelo.fecha.formatted(.dateTime.day().month(.abbreviated)))")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(color(modelo.veredicto), lineWidth: 2))
        .accessibilityElement(children: .combine)
    }

    private func tarjetaDeAvisos(_ avisos: [String]) -> some View {
        tarjeta {
            encabezadoDeTarjeta("Para revisar", icono: "exclamationmark.triangle", color: AppTheme.veredictoIncompleto)
            ForEach(avisos, id: \.self) {
                Text($0)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textPrimary)
            }
        }
    }

    private func tarjetaDeFalta(_ falta: ModeloDeResultado.Falta) -> some View {
        tarjeta {
            encabezadoDeTarjeta(falta.regla.nombre, icono: "xmark", color: AppTheme.veredictoNulo)
            Text(falta.violacion.medicion)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textPrimary)
            indicacion("Para el próximo intento", falta.regla.consejo)
            if let momento = falta.momento {
                Button { visor = PedidoDeVisor(momento: momento) } label: {
                    Label("Ver este momento", systemImage: "play.fill")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppTheme.textSecondary.opacity(0.6)))
                }
                .foregroundStyle(AppTheme.textPrimary)
                .accessibilityLabel("Ver en el video el momento de \(falta.regla.nombre)")
            }
        }
    }

    private func tarjetaSinEvaluar(_ regla: ReglaIPF) -> some View {
        tarjeta {
            encabezadoDeTarjeta(regla.nombre, icono: "questionmark", color: AppTheme.veredictoIncompleto)
            Text("No se pudo medir en este video.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.textPrimary)
            indicacion("Para poder medirlo", regla.comoMedirla)
        }
    }

    private func listaDeCumplidas(_ reglas: [ReglaIPF]) -> some View {
        VStack(spacing: 0) {
            ForEach(reglas, id: \.self) { regla in
                HStack(spacing: 8) {
                    Image(systemName: "checkmark")
                        .foregroundStyle(AppTheme.veredictoValido)
                        .accessibilityHidden(true)
                    Text(regla.nombre)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textPrimary)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(regla.nombre), cumple")
                if regla != reglas.last {
                    Divider().overlay(AppTheme.textSecondary.opacity(0.3))
                }
            }
        }
        .padding(.horizontal, 12)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func acciones(_ modelo: ModeloDeResultado) -> some View {
        let hayVideo = videoDelResultado.hayAlgoParaVer
        let esDeEsteResultado = videoDelResultado.esDeEsteResultado
        let principal = modelo.accionPrincipal(hayVideoDelResultado: esDeEsteResultado)
        let rotuloDelVideo = esDeEsteResultado ? "Ver análisis en video" : "Ver el análisis guardado"

        return VStack(spacing: 4) {
            Button {
                ejecutar(principal)
            } label: {
                Text(principal == .verVideo ? rotuloDelVideo : "Volver a analizar")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(AppTheme.botonPrincipal)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .foregroundStyle(AppTheme.textPrimary)

            if principal == .verVideo {
                botonSecundario("Volver a analizar") { ejecutar(.volverAAnalizar) }
            } else if hayVideo {
                botonSecundario(rotuloDelVideo) { ejecutar(.verVideo) }
            }

            Text("Ayuda para entrenar. No reemplaza a los árbitros.")
                .font(.caption)
                .foregroundStyle(AppTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private func botonSecundario(_ texto: String, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Text(texto)
                .font(.subheadline)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .foregroundStyle(AppTheme.textPrimary)
    }

    private func titulo(_ texto: String) -> some View {
        Text(texto)
            .font(.footnote)
            .foregroundStyle(AppTheme.textSecondary)
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func nota(_ texto: String) -> some View {
        Text(texto)
            .font(.footnote)
            .foregroundStyle(AppTheme.textSecondary)
    }

    private func tarjeta(@ViewBuilder _ contenido: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8, content: contenido)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func encabezadoDeTarjeta(_ texto: String, icono: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icono)
                .font(.body.weight(.semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(texto)
                .font(.headline)
                .foregroundStyle(AppTheme.textPrimary)
        }
    }

    private func indicacion(_ rotulo: String, _ texto: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Divider().overlay(AppTheme.textSecondary.opacity(0.3))
                .padding(.bottom, 4)
            Text(rotulo)
                .font(.footnote)
                .foregroundStyle(AppTheme.textSecondary)
            Text(texto)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    private func color(_ veredicto: Veredicto) -> Color {
        switch veredicto {
        case .valido: return AppTheme.veredictoValido
        case .nulo: return AppTheme.veredictoNulo
        case .incompleto: return AppTheme.veredictoIncompleto
        }
    }

    // MARK: - Datos

    private func ejecutar(_ accion: ModeloDeResultado.Accion) {
        switch accion {
        case .verVideo: visor = PedidoDeVisor(momento: nil)
        case .volverAAnalizar: eligiendoLevantamiento = true
        }
    }

    private func exportar() {
        let servicio = VideoService(context: context)
        exportacion.exportar(video: video, directorio: servicio.directorio, url: servicio.urlDelArchivo(de: video), fuente: nil)
    }

    private func cargar() {
        guard !cargado else { return }
        videoDelResultado = VideoDelResultado.buscar(para: video, en: VideoService(context: context).directorio)
        modelo = video.intento.flatMap { ModeloDeResultado(intento: $0, momentos: videoDelResultado.momentos) }
        cargado = true
    }
}
