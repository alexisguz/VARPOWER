import AVFoundation
import Foundation

/// Genera videos reales (sin personas) para probar la lectura con AVFoundation y Vision.
enum VideosDePrueba {

    /// Video de colores (64x64 por defecto) a `fps` cuadros por segundo, de `segundos` de duración.
    static func crear(en carpeta: URL, segundos: Int = 1, fps: Int = 10, ancho: Int = 64, alto: Int = 64) async throws -> URL {
        let url = carpeta.appending(path: "video-\(UUID().uuidString).mov")
        let escritor = try AVAssetWriter(outputURL: url, fileType: .mov)
        let entrada = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: ancho, AVVideoHeightKey: alto
        ])
        let adaptador = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: entrada, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: ancho, kCVPixelBufferHeightKey as String: alto
        ])
        escritor.add(entrada)
        escritor.startWriting()
        escritor.startSession(atSourceTime: .zero)

        for i in 0..<(segundos * fps) {
            while !entrada.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, ancho, alto, kCVPixelFormatType_32BGRA, nil, &buffer)
            adaptador.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps)))
        }
        entrada.markAsFinished()
        await escritor.finishWriting()
        guard escritor.status == .completed else { throw escritor.error ?? CocoaError(.fileWriteUnknown) }
        return url
    }
}
