import SwiftUI

/// Grabar con guía: ARKit marca en el piso dónde pararse y Vision avisa si se detecta al atleta.
struct ModoGuiadoView: View {
    let alGrabar: (URL) -> Void
    let alCerrar: () -> Void

    @State private var modelo = ModeloGuiado()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if CamaraGuiada.disponible {
                contenido
            } else {
                sinAR
            }
        }
        .onAppear {
            guard CamaraGuiada.disponible else { return }
            modelo.alGrabar = alGrabar
            UIApplication.shared.isIdleTimerDisabled = true
            modelo.iniciar()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            modelo.cerrar()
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

    private var contenido: some View {
        VStack(spacing: 8) {
            barraSuperior
            // La imagen se muestra entera (9:16): lo que se ve es lo que se graba. Los controles van encima.
            VistaAR(sesion: modelo.camara.sesion) { modelo.ubicarMarca(en: $0) }
                .overlay { esqueleto }
                .overlay(alignment: .top) { aviso.padding(8) }
                .aspectRatio(9 / 16, contentMode: .fit)
                .clipped()
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                distancia
                selectorDeLevantamiento
                botonDeGrabar
            }
            .padding(.bottom, 12)
        }
    }

    private var esqueleto: some View {
        Canvas { contexto, tamaño in
            guard let muestra = modelo.muestra else { return }
            let recta = CGRect(origin: .zero, size: tamaño)
            for hueso in Esqueleto.huesos(de: muestra, confianzaMinima: 0.3) {
                var linea = Path()
                linea.move(to: Esqueleto.punto(hueso.desde, en: recta))
                linea.addLine(to: Esqueleto.punto(hueso.hasta, en: recta))
                contexto.stroke(linea, with: .color(.green), lineWidth: 2)
            }
            for punto in Esqueleto.puntos(de: muestra, confianzaMinima: 0.3) {
                let centro = Esqueleto.punto(punto.ubicacion, en: recta)
                let circulo = Path(ellipseIn: CGRect(x: centro.x - 4, y: centro.y - 4, width: 8, height: 8))
                contexto.stroke(circulo, with: .color(punto.confianza < 0.5 ? .orange : .green), lineWidth: 2)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var aviso: some View {
        let estado = modelo.encuadre.actual
        let bien = estado == .completo
        return Label(estado.mensaje, systemImage: bien ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(bien ? Color.green : .yellow)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .combine)
    }

    private var distancia: some View {
        Group {
            if let metros = modelo.distancia {
                let ideal = (2.5...3.0).contains(metros)
                Text("Marca a \(metros.formatted(.number.precision(.fractionLength(1)))) m · \(ideal ? "ideal" : "ideal 2,5 a 3 m")")
                    .foregroundStyle(ideal ? Color.green : .white)
            } else {
                Text("Mové el iPhone y tocá el piso donde se para el atleta")
                    .foregroundStyle(.white)
            }
        }
        .font(.footnote.weight(.semibold))
        .multilineTextAlignment(.center)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
        .allowsHitTesting(false)
    }

    private var barraSuperior: some View {
        HStack {
            botonDeCerrar
            Spacer()
            if modelo.control.estaGrabando {
                Label("Grabando \(ControlDeCaptura.formatear(modelo.segundosGrabados))", systemImage: "circle.fill")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.white)
            } else {
                Text("Modo guiado")
                    .font(.headline)
                    .foregroundStyle(.white)
            }
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 16)
    }

    private var botonDeCerrar: some View {
        Button(action: alCerrar) {
            Image(systemName: "xmark")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(AppTheme.cardBackground, in: Circle())
        }
        .accessibilityLabel("Salir del modo guiado")
    }

    private var selectorDeLevantamiento: some View {
        Picker("Levantamiento", selection: $modelo.tipo) {
            Text("Sentadilla").tag(TipoLevantamiento.sentadilla)
            Text("Banca").tag(TipoLevantamiento.pressBanca)
            Text("Peso muerto").tag(TipoLevantamiento.pesoMuerto)
        }
        .pickerStyle(.segmented)
        .colorScheme(.dark)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 16)
        .disabled(modelo.control.estaGrabando)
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
        .accessibilityLabel(modelo.control.estaGrabando ? "Detener la grabación" : "Grabar")
    }

    private var sinAR: some View {
        VStack(spacing: 16) {
            Text("El modo guiado necesita un iPhone con realidad aumentada.")
                .foregroundStyle(AppTheme.textPrimary)
                .multilineTextAlignment(.center)
            PrimaryButton(title: "Volver a la cámara", action: alCerrar)
        }
        .padding(24)
    }
}
