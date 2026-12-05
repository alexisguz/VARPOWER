import SwiftUI

/// Lo que se dibuja sobre el video a partir del disco que se siguió: el recorrido de la barra y la velocidad.
enum DibujoDeLaBarra {

    /// El camino que hizo el centro del disco hasta el instante actual, con un punto en donde está ahora.
    static func recorrido(_ disco: DatosDelDisco, hasta tiempo: TimeInterval, en recta: CGRect, contexto: inout GraphicsContext) {
        let puntos = disco.recorrido.hasta(tiempo).map { Esqueleto.punto($0.ubicacion, en: recta) }
        guard let actual = puntos.last else { return }
        if puntos.count > 1 {
            var camino = Path()
            camino.move(to: puntos[0])
            for punto in puntos.dropFirst() { camino.addLine(to: punto) }
            // Un borde oscuro por detrás: el camino se tiene que ver sobre fondos claros y oscuros.
            contexto.stroke(camino, with: .color(.black.opacity(0.5)), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            contexto.stroke(camino, with: .color(AppTheme.accent), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        let radio: CGFloat = 5
        let punto = CGRect(x: actual.x - radio, y: actual.y - radio, width: radio * 2, height: radio * 2)
        contexto.fill(Path(ellipseIn: punto), with: .color(.white))
        contexto.stroke(Path(ellipseIn: punto), with: .color(AppTheme.accent), lineWidth: 2)
    }

    /// "v 0,29 m/s" al lado del disco, con signo: positiva si la barra sube, negativa si baja.
    static func velocidadEnVivo(_ disco: DatosDelDisco, en tiempo: TimeInterval, recta: CGRect, contexto: inout GraphicsContext) {
        guard let velocidad = disco.velocidad(en: tiempo), let actual = disco.recorrido.cerca(de: tiempo) else { return }
        let punto = Esqueleto.punto(actual.ubicacion, en: recta)
        etiqueta("v \(textoConSigno(velocidad))", en: CGPoint(x: punto.x + 52, y: punto.y), contexto: &contexto)
    }

    static func textoConSigno(_ velocidad: Double) -> String {
        let redondeada = abs(velocidad) < 0.005 ? 0 : velocidad
        return String(format: "%+.2f m/s", redondeada).replacingOccurrences(of: ".", with: ",")
    }

    /// Un texto sobre un fondo oscuro redondeado, centrado en `centro`.
    static func etiqueta(_ cadena: String, en centro: CGPoint, tamaño: Font = .caption.bold(), contexto: inout GraphicsContext) {
        let texto = contexto.resolve(Text(cadena).font(tamaño.monospacedDigit()).foregroundStyle(.white))
        let medida = texto.measure(in: CGSize(width: 240, height: 40))
        let caja = CGRect(x: centro.x - medida.width / 2 - 6, y: centro.y - medida.height / 2 - 3, width: medida.width + 12, height: medida.height + 6)
        contexto.fill(Path(roundedRect: caja, cornerRadius: caja.height / 2), with: .color(.black.opacity(0.65)))
        contexto.draw(texto, at: CGPoint(x: caja.midX, y: caja.midY), anchor: .center)
    }
}

/// La velocidad media de la subida, que aparece cuando la barra llega al bloqueo.
struct InsigniaDeVelocidadMedia: View {
    let velocidad: VelocidadDelLevantamiento

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(ResumenDeVelocidad.texto(velocidad.mediaConcentrica))
                .font(.title3.bold().monospacedDigit())
            Text("velocidad media de la subida")
                .font(.caption2)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Velocidad media de la subida: \(ResumenDeVelocidad.texto(velocidad.mediaConcentrica))")
    }
}
