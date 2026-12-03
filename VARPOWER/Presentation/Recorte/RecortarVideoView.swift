import SwiftUI

/// El atleta saca a mano lo que sobra del video (caminar hasta la barra, acomodarse, guardar el celular).
/// Dentro del tramo que elige, el análisis detecta solo dónde empieza y termina el levantamiento.
struct RecortarVideoView: View {
    let url: URL
    let titulo: String
    let onContinuar: (ClosedRange<TimeInterval>?) -> Void
    let onCancelar: () -> Void

    @State private var seleccion: SeleccionDeRecorte
    @State private var reproductor: ReproductorDeAnalisis?
    @State private var manijaActiva: SeleccionDeRecorte.Manija?

    init(
        url: URL,
        duracion: TimeInterval,
        rango: ClosedRange<TimeInterval>?,
        titulo: String,
        onContinuar: @escaping (ClosedRange<TimeInterval>?) -> Void,
        onCancelar: @escaping () -> Void
    ) {
        self.url = url
        self.titulo = titulo
        self.onContinuar = onContinuar
        self.onCancelar = onCancelar
        _seleccion = State(initialValue: SeleccionDeRecorte(duracion: duracion, rango: rango))
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 14) {
                EncabezadoDePantalla(titulo: titulo, accion: "Cancelar") {
                    reproductor?.detener()
                    onCancelar()
                }
                Text("Mové los extremos para dejar solo el levantamiento. Dejá al menos un segundo antes de empezar y otro después de terminar.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let reproductor {
                    CapaDeVideo(player: reproductor.player)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    controles(reproductor)
                    barra(reproductor)
                } else {
                    Spacer()
                }
                tiempos
                PrimaryButton(title: "Continuar") {
                    reproductor?.detener()
                    onContinuar(seleccion.rango)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
        }
        .onAppear {
            let nuevo = ReproductorDeAnalisis(url: url)
            nuevo.ir(a: seleccion.inicio)
            reproductor = nuevo
        }
        .onDisappear { reproductor?.detener() }
        .onChange(of: reproductor?.tiempo) { _, tiempo in
            // La vista previa se detiene al llegar al final del tramo elegido.
            if let reproductor, let tiempo, reproductor.estaReproduciendo, tiempo >= seleccion.fin {
                reproductor.reproducirOPausar()
                reproductor.ir(a: seleccion.fin)
            }
        }
    }

    // MARK: - Partes

    private func controles(_ reproductor: ReproductorDeAnalisis) -> some View {
        HStack {
            Button {
                verElTramo(reproductor)
            } label: {
                Label(reproductor.estaReproduciendo ? "Pausar" : "Ver el tramo",
                      systemImage: reproductor.estaReproduciendo ? "pause.fill" : "play.fill")
                    .frame(minHeight: 44)
            }
            Spacer()
            Button("Usar todo el video") {
                seleccion.usarElVideoEntero()
                reproductor.ir(a: 0)
            }
            .frame(minHeight: 44)
            .disabled(seleccion.esElVideoEntero)
        }
        .font(.body)
        .foregroundStyle(AppTheme.textoDeAcento)
    }

    private func barra(_ reproductor: ReproductorDeAnalisis) -> some View {
        GeometryReader { geo in
            // Las manijas tienen ancho: la escala de tiempo va entre sus centros.
            let margen: CGFloat = 14
            let ancho = max(geo.size.width - margen * 2, 1)
            let desde = margen + seleccion.posicion(de: seleccion.inicio, ancho: ancho)
            let hasta = margen + seleccion.posicion(de: seleccion.fin, ancho: ancho)
            let cursor = margen + seleccion.posicion(de: reproductor.tiempo, ancho: ancho)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(AppTheme.cardBackground)
                    .frame(width: ancho, height: 8)
                    .offset(x: margen)
                Rectangle()
                    .fill(AppTheme.accent.opacity(0.7))
                    .frame(width: max(hasta - desde, 0), height: 8)
                    .offset(x: desde)
                Rectangle()
                    .fill(AppTheme.textPrimary)
                    .frame(width: 2, height: 22)
                    .offset(x: cursor - 1)
                manija("chevron.compact.left", nombre: "Inicio del tramo", valor: seleccion.inicio, manija: .inicio, reproductor: reproductor)
                    .offset(x: desde - margen)
                manija("chevron.compact.right", nombre: "Final del tramo", valor: seleccion.fin, manija: .fin, reproductor: reproductor)
                    .offset(x: hasta - margen)
            }
            // El área que responde al dedo tiene que ocupar todo el ancho: `offset` no agranda el ZStack, y sin
            // esto la manija derecha quedaría dibujada fuera de ella.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { valor in
                        if reproductor.estaReproduciendo { reproductor.reproducirOPausar() }
                        let activa = manijaActiva ?? seleccion.manijaCercana(a: seleccion.tiempo(enLaPosicion: valor.startLocation.x - margen, ancho: ancho))
                        manijaActiva = activa
                        // Un toque suelto no mueve nada: solo muestra el cuadro de esa manija.
                        if abs(valor.translation.width) > 2 {
                            seleccion.mover(activa, a: seleccion.tiempo(enLaPosicion: valor.location.x - margen, ancho: ancho))
                        }
                        reproductor.ir(a: seleccion.tiempo(de: activa))
                    }
                    .onEnded { _ in manijaActiva = nil }
            )
        }
        .frame(height: 52)
    }

    /// Para VoiceOver la manija se ajusta de a medio segundo (deslizar hacia arriba o abajo con un dedo).
    private func manija(_ icono: String, nombre: String, valor: TimeInterval, manija: SeleccionDeRecorte.Manija, reproductor: ReproductorDeAnalisis) -> some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(AppTheme.botonPrincipal)
            .frame(width: 28, height: 44)
            .overlay(Image(systemName: icono).font(.title3.bold()).foregroundStyle(AppTheme.textPrimary))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(nombre)
            .accessibilityValue(SeleccionDeRecorte.formatear(valor))
            .accessibilityAdjustableAction { direccion in
                let paso: TimeInterval = direccion == .increment ? 0.5 : -0.5
                seleccion.mover(manija, a: valor + paso)
                reproductor.ir(a: seleccion.tiempo(de: manija))
            }
    }

    private var tiempos: some View {
        HStack {
            Text("Desde \(SeleccionDeRecorte.formatear(seleccion.inicio))")
            Spacer()
            Text("Dura \(SeleccionDeRecorte.formatear(seleccion.duracionElegida))")
                .foregroundColor(AppTheme.textSecondary)
            Spacer()
            Text("Hasta \(SeleccionDeRecorte.formatear(seleccion.fin))")
        }
        .font(.subheadline.monospacedDigit())
        .foregroundStyle(AppTheme.textPrimary)
    }

    private func verElTramo(_ reproductor: ReproductorDeAnalisis) {
        if !reproductor.estaReproduciendo, reproductor.tiempo < seleccion.inicio || reproductor.tiempo >= seleccion.fin - 0.1 {
            reproductor.ir(a: seleccion.inicio)
        }
        reproductor.reproducirOPausar()
    }
}
