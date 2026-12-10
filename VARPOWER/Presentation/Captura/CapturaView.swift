import SwiftUI

/// La cámara: grabar un levantamiento y pasarlo al análisis.
struct CapturaView: View {
    let alGrabar: (URL) -> Void
    let alElegirDeLaGaleria: () -> Void
    let alCerrar: () -> Void

    @State private var modelo = ModeloDeCaptura()
    @State private var enModoGuiado = false
    /// Solo al salir del modo guiado con la X: si se grabó, esta pantalla también se cierra.
    @State private var volverALaCamara = false
    @Environment(\.openURL) private var abrirURL

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch modelo.disponibilidad {
            case nil:
                ProgressView().tint(AppTheme.accent)
            case .lista:
                camara
            case .sinPermiso:
                sinAcceso(
                    icono: "video.slash",
                    titulo: "Necesitamos la cámara",
                    detalle: "Para grabar tu levantamiento, permití el acceso a la cámara en Ajustes. También podés elegir un video de la galería.",
                    conAjustes: true
                )
            case .sinCamara:
                sinAcceso(
                    icono: "video.slash",
                    titulo: "Este dispositivo no tiene cámara",
                    detalle: "Podés elegir un video de la galería.",
                    conAjustes: false
                )
            }
        }
        .task {
            modelo.alGrabar = alGrabar
            await modelo.preparar()
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            // El video se graba en vertical: la pantalla también.
            (UIApplication.shared.connectedScenes.first as? UIWindowScene)?
                .requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            modelo.cerrar()
        }
        .fullScreenCover(isPresented: $enModoGuiado, onDismiss: {
            if volverALaCamara { modelo.camara.reanudar() }
            volverALaCamara = false
        }) {
            ModoGuiadoView(
                alGrabar: alGrabar,
                alCerrar: {
                    volverALaCamara = true
                    enModoGuiado = false
                }
            )
        }
        .alert("No se pudo grabar", isPresented: Binding(
            get: { modelo.mensajeDeError != nil },
            set: { if !$0 { modelo.mensajeDeError = nil } }
        )) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(modelo.mensajeDeError ?? "")
        }
    }

    // MARK: - Cámara

    private var camara: some View {
        ZStack {
            VistaPreviaDeCamara(sesion: modelo.camara.sesion)
                .ignoresSafeArea()
            guia
            VStack(spacing: 0) {
                barraSuperior
                Spacer()
                if modelo.control.fase == .listo {
                    avisoDelTripode
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                }
                if modelo.control.fase == .listo && CamaraGuiada.disponible {
                    botonDeModoGuiado
                }
                selectorDeLentes
                barraInferior
            }
        }
    }

    /// Entra al modo con realidad aumentada, que comprueba que se detecte al atleta.
    private var botonDeModoGuiado: some View {
        Button {
            Task {
                await modelo.camara.pausar()
                enModoGuiado = true
            }
        } label: {
            Label("Modo guiado (AR)", systemImage: "arkit")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(.black.opacity(0.6), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.6), lineWidth: 1.5))
        }
        .padding(.bottom, 8)
    }

    /// El aviso de antes de grabar: sin cámara fija, el recorrido y la velocidad de la barra no valen.
    private var avisoDelTripode: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Usá un trípode", systemImage: "exclamationmark.triangle")
                .font(.subheadline.weight(.semibold))
            Text("Cámara fija, de costado y de cuerpo entero, con el disco a la vista. Si el celular se mueve, la velocidad y el recorrido de la barra no son confiables. Ubicate dentro de la guía.")
                .font(.footnote)
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.25), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    /// "60 fps": con qué cuadros por segundo se graba.
    private var etiquetaDeFps: some View {
        Text("\(modelo.cuadrosPorSegundo) fps")
            .font(.footnote.weight(.semibold).monospacedDigit())
            .foregroundStyle(modelo.cuadrosPorSegundo >= Int(CamaraDeCaptura.fpsDeseados) ? .white : Color.yellow)
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .background(.black.opacity(0.6), in: Capsule())
            .opacity(modelo.cuadrosPorSegundo > 0 ? 1 : 0)
            .accessibilityLabel("Grabando a \(modelo.cuadrosPorSegundo) cuadros por segundo")
    }

    /// La silueta de dónde pararse. Es solo una ayuda visual.
    private var guia: some View {
        GeometryReader { geo in
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.white.opacity(0.55), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .frame(width: geo.size.width * 0.86, height: geo.size.height * 0.7)
                .position(x: geo.size.width / 2, y: geo.size.height * 0.42)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var barraSuperior: some View {
        HStack {
            Button(action: alCerrar) {
                Image(systemName: "xmark")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.6), in: Circle())
            }
            .accessibilityLabel("Cerrar")
            Spacer()
            if modelo.control.estaGrabando {
                Label("Grabando \(ControlDeCaptura.formatear(modelo.segundosGrabados))", systemImage: "circle.fill")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.white)
                    .symbolRenderingMode(.palette)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 40)
                    .background(.black.opacity(0.6), in: Capsule())
            }
            Spacer()
            etiquetaDeFps
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var barraInferior: some View {
        HStack {
            Color.clear.frame(maxWidth: .infinity, maxHeight: 44)
            botonDeGrabar
            botonDeVoltear
                .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        .background(Color.black.opacity(0.55).ignoresSafeArea(edges: .bottom))
    }

    private var botonDeVoltear: some View {
        Button { modelo.voltear() } label: {
            Image(systemName: "arrow.triangle.2.circlepath.camera")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 52, height: 44)
                .overlay(Capsule().strokeBorder(.white.opacity(0.6), lineWidth: 1.5))
        }
        .opacity(modelo.control.fase == .listo && modelo.puedeVoltear ? 1 : 0)
        .allowsHitTesting(modelo.control.fase == .listo && modelo.puedeVoltear)
        .accessibilityLabel(modelo.esFrontal ? "Usar la cámara trasera" : "Usar la cámara frontal")
    }

    /// 0,5× / 1× / 3×: los lentes de la cámara trasera.
    private var selectorDeLentes: some View {
        HStack(spacing: 8) {
            ForEach(modelo.lentes) { lente in
                let elegido = lente.id == modelo.lenteElegido
                Button { modelo.elegirLente(lente) } label: {
                    Text(lente.etiqueta)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(elegido ? Color.yellow : .white)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(.black.opacity(0.6), in: Circle())
                }
                .accessibilityLabel("Lente \(lente.etiqueta)")
                .accessibilityAddTraits(elegido ? .isSelected : [])
            }
        }
        .opacity(modelo.control.fase == .listo && !modelo.esFrontal && !modelo.lentes.isEmpty ? 1 : 0)
        .allowsHitTesting(modelo.control.fase == .listo && !modelo.esFrontal)
        .padding(.bottom, 8)
    }

    private var botonDeGrabar: some View {
        Button { modelo.tocarBoton() } label: {
            ZStack {
                Circle().strokeBorder(.white, lineWidth: 4).frame(width: 72, height: 72)
                RoundedRectangle(cornerRadius: modelo.control.estaGrabando ? 6 : 27)
                    .fill(Color(red: 0.91, green: 0.20, blue: 0.20))
                    .frame(width: modelo.control.estaGrabando ? 28 : 54, height: modelo.control.estaGrabando ? 28 : 54)
            }
            .frame(width: 80, height: 80)
            .contentShape(Circle())
        }
        .animation(.easeInOut(duration: 0.15), value: modelo.control.estaGrabando)
        .accessibilityLabel(etiquetaDelBoton)
    }

    private var etiquetaDelBoton: String {
        switch modelo.control.fase {
        case .listo: return "Grabar"
        case .grabando: return "Detener la grabación"
        }
    }

    // MARK: - Sin cámara o sin permiso

    private func sinAcceso(icono: String, titulo: String, detalle: String, conAjustes: Bool) -> some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: alCerrar) {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(AppTheme.cardBackground, in: Circle())
                }
                .accessibilityLabel("Cerrar")
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            Spacer()
            VStack(spacing: 12) {
                Image(systemName: icono)
                    .font(.system(size: 44))
                    .foregroundStyle(AppTheme.textoDeAcento)
                    .accessibilityHidden(true)
                Text(titulo)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                    .multilineTextAlignment(.center)
                Text(detalle)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            Spacer()
            VStack(spacing: 8) {
                if conAjustes {
                    PrimaryButton(title: "Abrir Ajustes") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { abrirURL(url) }
                    }
                    SecondaryButton(title: "Elegir de la galería", icono: "photo", action: alElegirDeLaGaleria)
                } else {
                    PrimaryButton(title: "Elegir de la galería", action: alElegirDeLaGaleria)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
    }
}
