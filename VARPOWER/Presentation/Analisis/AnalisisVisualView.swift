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

    @State private var mostrarGrafico = true
    @State private var exportacion = ModeloDeExportacion()
    @State private var mostrarResumen = false
    /// Centro de la tarjeta del gráfico en la pantalla; nil hasta que se acomoda la primera vez.
    @State private var posicionDelGrafico: CGPoint?
    @State private var inicioDelArrastre: CGPoint?
    /// Cuánto se agrandó o achicó la tarjeta pellizcando (1 = el tamaño base).
    @State private var escalaDelGrafico: CGFloat = 1
    @State private var escalaAlEmpezar: CGFloat?

    private static let tamañoDelGrafico = CGSize(width: 300, height: 150)

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                if let reproductor, let modeloDeBanca {
                    pantalla(reproductor: reproductor, fuente: .banca(modeloDeBanca), resumen: modeloDeBanca.resumen, geo: geo, conSelector: false) {
                        VideoConMarcas(reproductor: reproductor, modelo: modeloDeBanca)
                    }
                } else if let reproductor, let modelo {
                    pantalla(reproductor: reproductor, fuente: .pose(modelo), resumen: modelo.resumen, geo: geo, conSelector: true) {
                        VideoConEsqueleto(reproductor: reproductor, modelo: modelo)
                    }
                } else if cargado {
                    VStack(spacing: 0) {
                        barraSuperior(conSelector: false, hayResumen: false, alExportar: nil)
                        sinAnalisis
                    }
                } else {
                    ProgressView().tint(AppTheme.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .exportacionDelAnalisis(exportacion)
        .task { cargar() }
        .onChange(of: tipo) { _, nuevo in recalcular(para: nuevo) }
        .onDisappear { reproductor?.detener() }
    }

    // MARK: - Partes

    /// El video ocupa toda la pantalla; encima van la barra de arriba, los controles de abajo y la tarjeta del gráfico (movible).
    private func pantalla(
        reproductor: ReproductorDeAnalisis,
        fuente: FuenteDelAnalisis,
        resumen: String,
        geo: GeometryProxy,
        conSelector: Bool,
        @ViewBuilder video: () -> some View
    ) -> some View {
        let grafico = fuente.grafico
        return ZStack {
            video()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                barraSuperior(conSelector: conSelector, hayResumen: true, alExportar: { exportar(fuente: fuente, reproductor: reproductor, geo: geo) })
                    .background(LinearGradient(colors: [.black.opacity(0.65), .clear], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
                Spacer()
                controles(reproductor: reproductor)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            }

            if mostrarGrafico {
                tarjetaDelGrafico(grafico: grafico, reproductor: reproductor, geo: geo)
            }
        }
        .sheet(isPresented: $mostrarResumen) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Qué detectó la app")
                        .font(.title3.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(resumen)
                        .font(.body)
                }
                .foregroundStyle(AppTheme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .presentationDetents([.medium, .large])
        }
    }

    private func barraSuperior(conSelector: Bool, hayResumen: Bool, alExportar: (() -> Void)?) -> some View {
        HStack(spacing: 10) {
            botonRedondo("xmark", rotulo: "Cerrar") { dismiss() }
            Spacer(minLength: 0)
            if conSelector { selectorDeLevantamiento }
            if hayResumen {
                botonRedondo(mostrarGrafico ? "chart.xyaxis.line" : "chart.line.uptrend.xyaxis", rotulo: mostrarGrafico ? "Ocultar el gráfico" : "Mostrar el gráfico", activo: mostrarGrafico) {
                    mostrarGrafico.toggle()
                }
                botonRedondo("info.circle", rotulo: "Qué detectó la app") { mostrarResumen = true }
                if let alExportar {
                    botonRedondo("square.and.arrow.up", rotulo: "Exportar el video con el análisis", accion: alExportar)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 16)
    }

    private func botonRedondo(_ icono: String, rotulo: String, activo: Bool = false, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Image(systemName: icono)
                .font(.body.weight(.semibold))
                .foregroundStyle(activo ? AppTheme.textoDeAcento : AppTheme.textPrimary)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityLabel(rotulo)
    }

    /// El gráfico semitransparente sobre el video. Se agarra del asa de arriba y se lleva adonde se quiera, también mientras
    /// el video se reproduce; tocar o arrastrar sobre la curva mueve el video.
    private func tarjetaDelGrafico(grafico: any DatosDelGrafico, reproductor: ReproductorDeAnalisis, geo: GeometryProxy) -> some View {
        let base = Self.tamañoDelGrafico
        let ancho = min(base.width * escalaDelGrafico, geo.size.width - 24)
        let tamaño = CGSize(width: ancho, height: base.height * escalaDelGrafico)
        let limites = limitesDelGrafico(geo: geo, ancho: ancho, alto: tamaño.height + 24)
        let centro = posicionDelGrafico ?? CGPoint(x: geo.size.width / 2, y: limites.minY)

        return VStack(spacing: 6) {
            Capsule()
                .fill(.white.opacity(0.55))
                .frame(width: 40, height: 5)
                .frame(width: ancho, height: 24)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(coordinateSpace: .global)
                        .onChanged { valor in
                            let base = inicioDelArrastre ?? centro
                            inicioDelArrastre = base
                            posicionDelGrafico = CGPoint(
                                x: min(max(base.x + valor.translation.width, limites.minX), limites.maxX),
                                y: min(max(base.y + valor.translation.height, limites.minY), limites.maxY)
                            )
                        }
                        .onEnded { _ in inicioDelArrastre = nil }
                )
                .accessibilityLabel("Mover el gráfico")
                .accessibilityHint("Arrastrá para llevarlo a otro lugar de la pantalla")
                .accessibilityAdjustableAction { direccion in
                    let paso: CGFloat = direccion == .increment ? 60 : -60
                    posicionDelGrafico = CGPoint(x: centro.x, y: min(max(centro.y + paso, limites.minY), limites.maxY))
                }
            GraficoDeAnalisis(modelo: grafico, tiempo: reproductor.tiempo, duracionDelVideo: reproductor.duracion, alMover: { reproductor.ir(a: $0) }, opacidadDelFondo: 0.35)
                .frame(width: ancho - 16, height: tamaño.height)
        }
        .padding(.bottom, 8)
        .frame(width: ancho)
        .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.18), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
        .position(centro)
        // Pellizcar sobre la tarjeta la agranda o la achica; sigue valiendo arrastrar la curva o el asa.
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { valor in
                    let inicio = escalaAlEmpezar ?? escalaDelGrafico
                    escalaAlEmpezar = inicio
                    escalaDelGrafico = min(max(inicio * valor.magnification, 0.6), 1.8)
                }
                .onEnded { _ in escalaAlEmpezar = nil }
        )
    }

    /// Genera y comparte el video con el análisis dibujado, con el gráfico donde lo dejó el usuario.
    private func exportar(fuente: FuenteDelAnalisis, reproductor: ReproductorDeAnalisis, geo: GeometryProxy) {
        let servicio = VideoService(context: context)
        exportacion.exportar(
            video: video,
            directorio: servicio.directorio,
            url: servicio.urlDelArchivo(de: video),
            fuente: fuente,
            disposicion: disposicionDelGrafico(reproductor: reproductor, geo: geo)
        )
    }

    /// La tarjeta del gráfico respecto del video (no de la pantalla): el video está ajustado a la pantalla entera.
    private func disposicionDelGrafico(reproductor: ReproductorDeAnalisis, geo: GeometryProxy) -> DisposicionDelGrafico {
        let base = Self.tamañoDelGrafico
        let ancho = min(base.width * escalaDelGrafico, geo.size.width - 24)
        let alturaDelGrafico = base.height * escalaDelGrafico
        let limites = limitesDelGrafico(geo: geo, ancho: ancho, alto: alturaDelGrafico + 24)
        let centro = posicionDelGrafico ?? CGPoint(x: geo.size.width / 2, y: limites.minY)
        let insets = geo.safeAreaInsets
        let pantalla = CGRect(x: -insets.leading, y: -insets.top, width: geo.size.width + insets.leading + insets.trailing, height: geo.size.height + insets.top + insets.bottom)
        let video = Esqueleto.rectaDelVideo(tamaño: reproductor.tamañoDelVideo, en: pantalla)
        guard video.width > 0, video.height > 0 else { return DisposicionDelGrafico() }
        return DisposicionDelGrafico(
            centro: CGPoint(x: min(max((centro.x - video.minX) / video.width, 0.05), 0.95), y: min(max((centro.y - video.minY) / video.height, 0.05), 0.95)),
            anchoRelativo: min(ancho / video.width, 1),
            tamañoNatural: CGSize(width: ancho, height: alturaDelGrafico + 38),
            alturaDelGrafico: alturaDelGrafico
        )
    }

    /// Dónde puede quedar el centro de la tarjeta: dentro de la pantalla y sin tapar los botones de arriba ni los controles.
    private func limitesDelGrafico(geo: GeometryProxy, ancho: CGFloat, alto: CGFloat) -> (minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat) {
        let arriba = geo.safeAreaInsets.top + 72
        let abajo = geo.size.height + geo.safeAreaInsets.bottom - 120
        let alturaTotal = alto + 6 + 8
        return (
            minX: ancho / 2 + 8,
            maxX: max(ancho / 2 + 8, geo.size.width - ancho / 2 - 8),
            minY: arriba + alturaTotal / 2,
            maxY: max(arriba + alturaTotal / 2, abajo - alturaTotal / 2)
        )
    }

    /// La banca no está: se analiza marcando discos y cadera, no con la pose.
    private var selectorDeLevantamiento: some View {
        Menu {
            Picker("Levantamiento", selection: $tipo) {
                ForEach([TipoLevantamiento.sentadilla, .pesoMuerto], id: \.self) { Text($0.nombre).tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(tipo.nombre).font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }
            .foregroundStyle(AppTheme.textPrimary)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(.ultraThinMaterial, in: Capsule())
        }
        .accessibilityLabel("Levantamiento: \(tipo.nombre)")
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
                    .frame(width: 56, height: 56)
                    .background(.ultraThinMaterial, in: Circle())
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
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(.ultraThinMaterial, in: Capsule())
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
