import CoreImage
import UIKit

/// Turns a photo into a `SpatialScene`: subject mask, depth map and filled background.
enum SpatialProcessor {
    enum Event {
        case stage(String)
        case preview(UIImage)
        case subject(UIImage)
    }

    enum Failure: LocalizedError {
        case unreadable
        var errorDescription: String? { "That photo couldn't be read. Try another one." }
    }

    /// Big enough for sharp iPad zoom, small enough to stay fast and memory-friendly.
    static let maxDimension: CGFloat = 4096
    static let previewDimension: CGFloat = 1800

    static func process(data: Data, onEvent: @escaping (Event) -> Void) async throws -> SpatialScene {
        try await Task.detached(priority: .userInitiated) {
            try Self.run(data: data, onEvent: onEvent)
        }.value
    }

    private static func run(data: Data, onEvent: (Event) -> Void) throws -> SpatialScene {
        let ctx = RenderContext.shared

        // 1. Load at full resolution with the right orientation.
        guard var input = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            throw Failure.unreadable
        }
        input = input.atOrigin
        let inputLong = max(input.extent.width, input.extent.height)
        if inputLong > maxDimension {
            input = input.lanczos(scale: maxDimension / inputLong)
        }
        guard let cg = ctx.ci.createCGImage(input, from: input.extent, format: .RGBA8, colorSpace: ctx.p3) else {
            throw Failure.unreadable
        }
        let original = CIImage(cgImage: cg)
        let ext = original.extent
        let long = max(ext.width, ext.height)
        onEvent(.preview(UIImage(cgImage: cg)))

        // 2. Find the main subject at full resolution.
        onEvent(.stage("Finding the subject…"))
        let rawMask: CIImage? = try? SubjectSegmenter.mask(for: cg)
        let hasSubject = rawMask != nil
        let mask = ctx.materialize(rawMask ?? CIImage(color: .black).cropped(to: ext), gray: true)

        var subjectCenter = CGPoint(x: 0.5, y: 0.5)
        if hasSubject {
            let small = mask.lanczos(scale: min(1, 1024 / long))
            let glow = CIImage(color: .white).cropped(to: small.extent).masked(by: small)
            if let glowCG = ctx.ci.createCGImage(glow, from: small.extent, format: .RGBA8, colorSpace: ctx.srgb) {
                onEvent(.subject(UIImage(cgImage: glowCG)))
                subjectCenter = centroid(of: glowCG) ?? subjectCenter
            }
        }

        // 3. Depth.
        onEvent(.stage("Measuring depth…"))
        let depthSmall = DepthEstimator.estimate(cg) ?? DepthEstimator.fallback(aspect: ext.width / ext.height)
        var depth = depthSmall.stretched(to: ext)

        // 4. Separate the layers and fill the hole behind the subject.
        onEvent(.stage("Building the 3D scene…"))
        var background = original
        var subject = CIImage.empty().cropped(to: ext)
        if hasSubject {
            // Grow the hole a little so no subject edge color is left in the background.
            let hole = mask
                .applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: max(3, long * 0.008)])
                .clampedToExtent()
                .applyingGaussianBlur(sigma: 2)
                .cropped(to: ext)
            background = BackgroundFiller.fill(original, hole: hole)
            depth = BackgroundFiller.fill(depth, hole: hole)
            subject = original.masked(by: mask)
        }
        depth = depth.clampedToExtent()
            .applyingGaussianBlur(sigma: Double(long * 0.003))
            .cropped(to: ext)

        let full = SceneLayers(extent: ext,
                               subject: ctx.materialize(subject),
                               background: ctx.materialize(background),
                               depth: ctx.materialize(depth, gray: true))
        let previewScale = min(1, previewDimension / long)
        let preview = previewScale < 1 ? full.scaled(by: previewScale) : full

        onEvent(.stage("Almost there…"))
        return SpatialScene(full: full, preview: preview, subjectCenter: subjectCenter, hasSubject: hasSubject)
    }

    /// Alpha-weighted center of the mask, in 0...1 with y pointing up (Core Image style).
    private static func centroid(of image: CGImage) -> CGPoint? {
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h)
        // White subject drawn over black: gray value equals mask coverage.
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h,
                                          bitsPerComponent: 8, bytesPerRow: w,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        var sx = 0.0, sy = 0.0, total = 0.0
        for y in 0..<h {
            for x in 0..<w {
                let a = Double(pixels[y * w + x])
                if a > 0 { sx += a * Double(x); sy += a * Double(y); total += a }
            }
        }
        guard total > 0 else { return nil }
        // Row 0 of the bitmap is the top of the image; flip to y-up.
        return CGPoint(x: sx / total / Double(w), y: 1 - sy / total / Double(h))
    }
}
