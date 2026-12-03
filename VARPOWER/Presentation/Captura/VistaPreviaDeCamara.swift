import AVFoundation
import SwiftUI

final class VistaPreviaUIKit: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var capa: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

/// Lo que ve la cámara, llenando la pantalla.
struct VistaPreviaDeCamara: UIViewRepresentable {
    let sesion: AVCaptureSession

    func makeUIView(context: Context) -> VistaPreviaUIKit {
        let vista = VistaPreviaUIKit()
        vista.backgroundColor = .black
        vista.capa.session = sesion
        vista.capa.videoGravity = .resizeAspectFill
        if let conexion = vista.capa.connection, conexion.isVideoRotationAngleSupported(90) {
            conexion.videoRotationAngle = 90
        }
        return vista
    }

    func updateUIView(_ vista: VistaPreviaUIKit, context: Context) {}
}
