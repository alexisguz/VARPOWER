import ARKit
import RealityKit
import SwiftUI

/// La cámara con la guía en 3D: al tocar el piso se ubica dónde se tiene que parar el atleta
/// (un círculo) y hacia dónde mirar (una flecha), para que quede de costado.
struct VistaAR: UIViewRepresentable {
    let sesion: ARSession
    let alUbicar: (SIMD3<Float>) -> Void

    func makeCoordinator() -> Coordinador { Coordinador(alUbicar: alUbicar) }

    func makeUIView(context: Context) -> ARView {
        #if targetEnvironment(simulator)
        return ARView(frame: .zero)
        #else
        let vista = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        vista.session = sesion
        context.coordinator.vista = vista
        vista.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinador.tocar(_:))))
        return vista
        #endif
    }

    func updateUIView(_ vista: ARView, context: Context) {}

    @MainActor
    final class Coordinador: NSObject {
        weak var vista: ARView?
        private var ancla: AnchorEntity?
        let alUbicar: (SIMD3<Float>) -> Void

        init(alUbicar: @escaping (SIMD3<Float>) -> Void) {
            self.alUbicar = alUbicar
        }

        @objc func tocar(_ gesto: UITapGestureRecognizer) {
            #if !targetEnvironment(simulator)
            guard let vista,
                  let toque = vista.raycast(from: gesto.location(in: vista), allowing: .estimatedPlane, alignment: .horizontal).first
            else { return }
            let posicion = SIMD3(toque.worldTransform.columns.3.x, toque.worldTransform.columns.3.y, toque.worldTransform.columns.3.z)
            if let ancla { vista.scene.removeAnchor(ancla) }
            let nueva = Self.marca(en: posicion, mirandoDesde: vista.cameraTransform.translation)
            vista.scene.addAnchor(nueva)
            ancla = nueva
            alUbicar(posicion)
            #endif
        }

        /// Círculo de 90 cm y una flecha perpendicular a la cámara.
        private static func marca(en posicion: SIMD3<Float>, mirandoDesde camara: SIMD3<Float>) -> AnchorEntity {
            let ancla = AnchorEntity(world: posicion)
            let rojo = UnlitMaterial(color: UIColor(red: 0.91, green: 0.20, blue: 0.20, alpha: 0.55))
            let blanco = UnlitMaterial(color: .white)
            ancla.addChild(ModelEntity(mesh: .generateCylinder(height: 0.004, radius: 0.45), materials: [rojo]))

            // Se gira todo el conjunto para que +X quede cruzado respecto de la línea de la cámara.
            let flecha = Entity()
            let direccion = camara - posicion
            flecha.orientation = simd_quatf(angle: atan2(direccion.x, direccion.z), axis: [0, 1, 0])
            let palo = ModelEntity(mesh: .generateBox(width: 0.6, height: 0.006, depth: 0.05), materials: [blanco])
            palo.position = [0.1, 0.008, 0]
            flecha.addChild(palo)
            for lado: Float in [-1, 1] {
                let punta = ModelEntity(mesh: .generateBox(width: 0.22, height: 0.006, depth: 0.05), materials: [blanco])
                punta.orientation = simd_quatf(angle: lado * Float.pi / 4, axis: [0, 1, 0])
                punta.position = SIMD3<Float>(0.322, 0.008, lado * 0.078)
                flecha.addChild(punta)
            }
            ancla.addChild(flecha)
            return ancla
        }
    }
}
