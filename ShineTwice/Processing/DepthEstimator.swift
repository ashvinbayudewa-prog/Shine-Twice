import CoreImage
import CoreImage.CIFilterBuiltins
import CoreML
import Vision

/// Estimates depth from a single photo with Apple's Depth Anything V2 Core ML model.
/// Drop `DepthAnythingV2SmallF16.mlpackage` (or any depth model with "depth" in its name)
/// into the ShineTwice folder. Without it the app uses a simple ground-plane depth.
enum DepthEstimator {
    static let model: VNCoreMLModel? = {
        let urls = Bundle.main.urls(forResourcesWithExtension: "mlmodelc", subdirectory: nil) ?? []
        guard let url = urls.first(where: { $0.lastPathComponent.lowercased().contains("depth") }) else {
            return nil
        }
        let config = MLModelConfiguration()
        config.computeUnits = .all
        guard let ml = try? MLModel(contentsOf: url, configuration: config) else { return nil }
        return try? VNCoreMLModel(for: ml)
    }()

    static var isModelAvailable: Bool { model != nil }

    /// Returns depth normalized to 0 (far) ... 1 (near), at the model's own resolution.
    static func estimate(_ cgImage: CGImage) -> CIImage? {
        guard let model else { return nil }
        let request = VNCoreMLRequest(model: model)
        request.imageCropAndScaleOption = .scaleFill
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do { try handler.perform([request]) } catch { return nil }

        var width = 0, height = 0
        var values: [Float] = []

        if let obs = request.results?.first as? VNPixelBufferObservation {
            guard let read = readPixelBuffer(obs.pixelBuffer) else { return nil }
            (width, height, values) = read
        } else if let obs = request.results?.first as? VNCoreMLFeatureValueObservation,
                  let array = obs.featureValue.multiArrayValue {
            let shape = array.shape.map { $0.intValue }
            guard shape.count >= 2 else { return nil }
            height = shape[shape.count - 2]
            width = shape[shape.count - 1]
            values = (0..<(width * height)).map { array[$0].floatValue }
        } else {
            return nil
        }
        return normalizedImage(values, width: width, height: height)
    }

    /// A believable fallback: bottom of the frame is near, top is far.
    static func fallback(aspect: CGFloat) -> CIImage {
        let rect = CGRect(x: 0, y: 0, width: 512, height: max(1, (512 / aspect).rounded()))
        let gradient = CIFilter.linearGradient()
        gradient.point0 = CGPoint(x: 0, y: 0)
        gradient.point1 = CGPoint(x: 0, y: rect.height)
        gradient.color0 = CIColor(red: 0.8, green: 0.8, blue: 0.8)
        gradient.color1 = CIColor(red: 0, green: 0, blue: 0)
        return (gradient.outputImage ?? CIImage(color: .gray)).cropped(to: rect)
    }

    private static func readPixelBuffer(_ buffer: CVPixelBuffer) -> (Int, Int, [Float])? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let format = CVPixelBufferGetPixelFormatType(buffer)
        var values = [Float](repeating: 0, count: width * height)

        for y in 0..<height {
            let row = base.advanced(by: y * rowBytes)
            switch format {
            case kCVPixelFormatType_OneComponent16Half,
                 kCVPixelFormatType_DepthFloat16,
                 kCVPixelFormatType_DisparityFloat16:
                #if arch(arm64)
                let p = row.assumingMemoryBound(to: Float16.self)
                for x in 0..<width { values[y * width + x] = Float(p[x]) }
                #else
                return nil
                #endif
            case kCVPixelFormatType_OneComponent32Float,
                 kCVPixelFormatType_DepthFloat32,
                 kCVPixelFormatType_DisparityFloat32:
                let p = row.assumingMemoryBound(to: Float.self)
                for x in 0..<width { values[y * width + x] = p[x] }
            case kCVPixelFormatType_OneComponent8:
                let p = row.assumingMemoryBound(to: UInt8.self)
                for x in 0..<width { values[y * width + x] = Float(p[x]) / 255 }
            default:
                return nil
            }
        }
        return (width, height, values)
    }

    /// Depth Anything outputs relative inverse depth (bigger = closer). Stretch the 1st–99th
    /// percentile to 0...1 so every photo gets a full, strong depth range.
    private static func normalizedImage(_ values: [Float], width: Int, height: Int) -> CIImage? {
        guard width > 0, height > 0, values.count == width * height else { return nil }
        let sorted = values.filter { $0.isFinite }.sorted()
        guard !sorted.isEmpty else { return nil }
        let lo = sorted[Int(Float(sorted.count - 1) * 0.01)]
        let hi = sorted[Int(Float(sorted.count - 1) * 0.99)]
        let range = max(hi - lo, 1e-6)
        let normalized = values.map { min(max(($0 - lo) / range, 0), 1) }
        let data = normalized.withUnsafeBufferPointer { Data(buffer: $0) }
        return CIImage(bitmapData: data, bytesPerRow: width * MemoryLayout<Float>.size,
                       size: CGSize(width: width, height: height), format: .Rf, colorSpace: nil)
            .grayFromRed
    }
}
