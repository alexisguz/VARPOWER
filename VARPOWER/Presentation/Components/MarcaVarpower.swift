import SwiftUI

struct LogoVarpower: View {
    var body: some View {
        ZStack {
            VDelLogo().fill(Color(white: 0.96))
            BarraDelLogo().fill(AppTheme.textoDeAcento)
        }
        .aspectRatio(904.0 / 715.0, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private enum Dibujo {
    static let ancho: CGFloat = 904
    static let alto: CGFloat = 715

    static func escalar(_ rect: CGRect) -> (x: CGFloat, y: CGFloat) {
        (rect.width / ancho, rect.height / alto)
    }
}

private struct VDelLogo: Shape {
    func path(in rect: CGRect) -> Path {
        let (ex, ey) = Dibujo.escalar(rect)
        func punto(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (x - 60) * ex, y: rect.minY + (y - 134) * ey)
        }
        var path = Path()
        path.move(to: punto(207, 233))
        path.addLine(to: punto(373, 233))
        path.addLine(to: punto(512, 568))
        path.addLine(to: punto(651, 233))
        path.addLine(to: punto(817, 233))
        path.addLine(to: punto(512, 849))
        path.closeSubpath()
        return path
    }
}

private struct BarraDelLogo: Shape {
    func path(in rect: CGRect) -> Path {
        let (ex, ey) = Dibujo.escalar(rect)
        func caja(_ x: CGFloat, _ y: CGFloat, _ ancho: CGFloat, _ alto: CGFloat, _ radio: CGFloat) -> Path {
            Path(
                roundedRect: CGRect(x: rect.minX + (x - 60) * ex, y: rect.minY + (y - 134) * ey, width: ancho * ex, height: alto * ey),
                cornerSize: CGSize(width: radio * ex, height: radio * ey)
            )
        }
        var path = Path()
        path.addPath(caja(60, 307, 904, 34, 17))
        path.addPath(caja(150, 134, 58, 380, 12))
        path.addPath(caja(104, 194, 36, 260, 10))
        path.addPath(caja(816, 134, 58, 380, 12))
        path.addPath(caja(884, 194, 36, 260, 10))
        return path
    }
}

struct MarcaVarpower: View {
    var grande = false

    @ScaledMetric(relativeTo: .title2) private var altoChico: CGFloat = 34
    @ScaledMetric(relativeTo: .largeTitle) private var altoGrande: CGFloat = 64

    var body: some View {
        HStack(spacing: grande ? 12 : 8) {
            LogoVarpower()
                .frame(height: grande ? altoGrande : altoChico)
            Text("VARPOWER")
                .font(grande ? .largeTitle.weight(.heavy) : .subheadline.weight(.semibold))
                .tracking(grande ? 1 : 1.5)
                .foregroundStyle(AppTheme.textPrimary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("VARPOWER")
    }
}

#Preview {
    VStack(spacing: 32) {
        MarcaVarpower(grande: true)
        MarcaVarpower()
    }
    .padding()
    .background(AppTheme.background)
}
