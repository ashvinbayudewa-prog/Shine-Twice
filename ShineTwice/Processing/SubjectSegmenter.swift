import CoreImage
import Vision

/// Finds the main subject(s) with Apple's on-device "lift subject" model.
enum SubjectSegmenter {
    /// Returns a grayscale mask at the full resolution of `cgImage` (white = subject),
    /// or nil when no subject is found.
    static func mask(for cgImage: CGImage) throws -> CIImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])
        guard let result = request.results?.first, !result.allInstances.isEmpty else { return nil }

        // Scaled to the input image size, so edges stay crisp at full resolution.
        let buffer = try result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler)
        let mask = CIImage(cvPixelBuffer: buffer).grayFromRed.atOrigin
        let target = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        return mask.extent == target ? mask : mask.stretched(to: target)
    }
}
