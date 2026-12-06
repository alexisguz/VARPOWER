import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import VARPOWER

@MainActor
@Suite("Exportar el video con el análisis", .serialized)
struct ExportacionDelAnalisisTests {

    /// Un video gris liso de 320x568, 30 fps.
    private func crearVideoGris(segundos: Int) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "gris-\(UUID().uuidString).mov")
        let escritor = try AVAssetWriter(outputURL: url, fileType: .mov)
        let entrada = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 568])
        let adaptador = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: entrada, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 568
        ])
        escritor.add(entrada)
        escritor.startWriting()
        escritor.startSession(atSourceTime: .zero)
        for i in 0..<(segundos * 30) {
            while !entrada.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 320, 568, kCVPixelFormatType_32BGRA, nil, &buffer)
            let pixeles = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixeles, [])
            memset(CVPixelBufferGetBaseAddress(pixeles), 128, CVPixelBufferGetBytesPerRow(pixeles) * 568)
            CVPixelBufferUnlockBaseAddress(pixeles, [])
            adaptador.append(pixeles, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 30))
        }
        entrada.markAsFinished()
        await escritor.finishWriting()
        try #require(escritor.status == .completed)
        return url
    }

    private func seguimiento(segundos: Double) -> SeguimientoDeBanca {
        let posiciones = stride(from: 0.0, through: segundos, by: 1.0 / 30).map { t in
            PosicionSeguida(tiempo: t, centroX: 0.5, centroY: 0.5 + 0.2 * sin(t * .pi), ancho: 0.1, alto: 0.1, confianza: 0.9)
        }
        return SeguimientoDeBanca(diametroDelDisco: 0.1, discoCercano: posiciones)
    }

    private func cuadro(de url: URL, en segundos: Double) throws -> CGImage {
        let generador = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generador.appliesPreferredTrackTransform = true
        generador.requestedTimeToleranceBefore = .zero
        generador.requestedTimeToleranceAfter = .zero
        return try generador.copyCGImage(at: CMTime(seconds: segundos, preferredTimescale: 600), actualTime: nil)
    }

    /// Cuántos píxeles se apartan del gris liso del video original.
    private func pixelesDistintos(_ imagen: CGImage) -> Int {
        let ancho = imagen.width, alto = imagen.height
        var datos = [UInt8](repeating: 0, count: ancho * alto * 4)
        let contexto = CGContext(data: &datos, width: ancho, height: alto, bitsPerComponent: 8, bytesPerRow: ancho * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        contexto?.draw(imagen, in: CGRect(x: 0, y: 0, width: ancho, height: alto))
        var distintos = 0
        for i in stride(from: 0, to: datos.count, by: 4) where abs(Int(datos[i]) - Int(datos[i + 1])) > 25 || abs(Int(datos[i]) - 128) > 40 {
            distintos += 1
        }
        return distintos
    }

    @Test("Genera un video con el recorrido y el gráfico dibujados encima")
    func exportaConLaCapa() async throws {
        let origen = try await crearVideoGris(segundos: 2)
        let fuente = FuenteDelAnalisis.banca(ModeloDeBancaVisual(seguimiento: seguimiento(segundos: 2), duracionDelVideo: 2))

        let destino = try await ExportadorDeVideo.exportar(url: origen, fuente: fuente, disposicion: DisposicionDelGrafico()) { _ in }

        let duracion = try await AVURLAsset(url: destino).load(.duration).seconds
        #expect(abs(duracion - 2) < 0.2)
        let conCapa = pixelesDistintos(try cuadro(de: destino, en: 1.0))
        let sinCapa = pixelesDistintos(try cuadro(de: origen, en: 1.0))
        #expect(sinCapa == 0)
        #expect(conCapa > 500, "El cuadro exportado debería tener el gráfico y la barra dibujados (\(conCapa) píxeles distintos)")
    }

    @Test("Con recorte exporta solo ese tramo")
    func exportaElTramo() async throws {
        let origen = try await crearVideoGris(segundos: 3)
        let fuente = FuenteDelAnalisis.banca(ModeloDeBancaVisual(seguimiento: seguimiento(segundos: 3), duracionDelVideo: 3, rango: 1...2))

        let destino = try await ExportadorDeVideo.exportar(url: origen, fuente: fuente, disposicion: DisposicionDelGrafico()) { _ in }

        let duracion = try await AVURLAsset(url: destino).load(.duration).seconds
        #expect(abs(duracion - 1) < 0.2, "Duración \(duracion)")
    }
}
