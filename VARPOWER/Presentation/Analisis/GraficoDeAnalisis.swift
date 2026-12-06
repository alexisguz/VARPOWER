import SwiftUI

/// La curva de altura del punto que se sigue (cadera o barra), con el tramo analizado sombreado,
/// las marcas (fondo, rebote...) y la posición actual del video. Arrastrar el dedo mueve el video.
struct GraficoDeAnalisis: View {
    let modelo: any DatosDelGrafico
    /// Instante actual del video, la duración del video completo y qué hacer cuando se toca o arrastra la curva.
    let tiempo: TimeInterval
    let duracionDelVideo: TimeInterval
    let alMover: (TimeInterval) -> Void
    /// Cuánto tapa el fondo del gráfico (1 = opaco). Sobre el video a pantalla completa se usa menos, para ver lo que hay detrás.
    var opacidadDelFondo: Double = 1

    var body: some View {
        let rango = modelo.rango
        // Con recorte el eje va de un borde al otro del fragmento; sin recorte, abarca el video entero.
        let fragmento = FragmentoDeVideo(rango: rango, duracionDelVideo: rango == nil ? max(duracionDelVideo, modelo.duracion) : modelo.duracion)

        VStack(spacing: 4) {
            HStack {
                Text(modelo.nombreDeLaCurva)
                    .font(.caption2)
                    .foregroundColor(AppTheme.textSecondary)
                Spacer()
                leyenda
            }

            GeometryReader { geo in
                let geometria = GeometriaDelGrafico(duracion: fragmento.duracion, rangoDeAltura: modelo.rangoDeAltura, tamaño: geo.size, inicio: fragmento.inicio)
                Canvas { contexto, tamaño in
                    // Tramo analizado
                    if let tramo = modelo.tramo {
                        let desde = geometria.x(paraTiempo: tramo.inicio)
                        let hasta = geometria.x(paraTiempo: tramo.fin)
                        contexto.fill(Path(CGRect(x: desde, y: 0, width: hasta - desde, height: tamaño.height)), with: .color(AppTheme.accent.opacity(0.18)))
                    }

                    // Curva
                    var curva = Path()
                    for (indice, muestra) in modelo.curva.filter({ fragmento.contiene($0.timestamp) }).enumerated() {
                        let punto = geometria.punto(muestra)
                        indice == 0 ? curva.move(to: punto) : curva.addLine(to: punto)
                    }
                    contexto.stroke(curva, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 2, lineJoin: .round))

                    // Marcas
                    for marca in modelo.marcas {
                        let x = geometria.x(paraTiempo: marca.tiempo)
                        let color: Color = marca.tipo == .violacion ? .red : .cyan
                        var linea = Path()
                        linea.move(to: CGPoint(x: x, y: 0))
                        linea.addLine(to: CGPoint(x: x, y: tamaño.height))
                        contexto.stroke(linea, with: .color(color), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }

                    // Posición actual
                    let xActual = geometria.x(paraTiempo: tiempo)
                    var cursor = Path()
                    cursor.move(to: CGPoint(x: xActual, y: 0))
                    cursor.addLine(to: CGPoint(x: xActual, y: tamaño.height))
                    contexto.stroke(cursor, with: .color(.yellow), style: StrokeStyle(lineWidth: 2))
                }
                .background(AppTheme.cardBackground.opacity(opacidadDelFondo))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .topLeading) { etiquetasDeMarcas(geometria: geometria) }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { valor in alMover(geometria.tiempo(paraX: valor.location.x)) }
                )
            }

            HStack {
                Text("0 s")
                Spacer()
                Text(String(format: "%.1f s", fragmento.relativo(tiempo)))
                    .foregroundColor(.yellow)
                    .monospacedDigit()
                Spacer()
                Text(String(format: "%.1f s", fragmento.duracion))
            }
            .font(.caption2)
            .foregroundColor(AppTheme.textSecondary)
        }
    }

    private var leyenda: some View {
        HStack(spacing: 10) {
            if modelo.tramo != nil { rotulo("Tramo analizado", AppTheme.accent) }
            if modelo.marcas.contains(where: { $0.tipo == .violacion }) { rotulo("Violación", .red) }
        }
    }

    private func rotulo(_ texto: String, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(texto).font(.caption2).foregroundColor(AppTheme.textSecondary)
        }
    }

    /// Texto de cada marca, pegado a su línea.
    private func etiquetasDeMarcas(geometria: GeometriaDelGrafico) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(modelo.marcas) { marca in
                let x = geometria.x(paraTiempo: marca.tiempo)
                Text(marca.titulo)
                    .font(.caption2.bold())
                    .foregroundColor(marca.tipo == .violacion ? .red : .cyan)
                    .padding(.horizontal, 3)
                    .background(AppTheme.cardBackground.opacity(0.85))
                    .fixedSize()
                    // Se acomoda a un costado de la línea para no salirse del gráfico.
                    .offset(x: x > geometria.tamaño.width * 0.7 ? x - 4 : x + 3, y: 2)
                    .alignmentGuide(.leading) { dimension in x > geometria.tamaño.width * 0.7 ? dimension.width : 0 }
            }
        }
        .allowsHitTesting(false)
    }
}
