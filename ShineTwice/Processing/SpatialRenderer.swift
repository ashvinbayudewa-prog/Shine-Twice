import CoreImage
import CoreImage.CIFilterBuiltins

/// Draws one frame of the 3D scene for a given device tilt.
/// The same code drives the live preview and the Instagram video export.
final class SpatialRenderer {
    static let shared = SpatialRenderer()

    /// Depth plane that stays still. Everything farther moves the other way to the subject.
    let focus: CGFloat = 0.8
    /// Slight zoom so moving edges never show.
    let overscan: CGFloat = 1.06

    private let warp: CIKernel?

    private init() {
        if let url = Bundle.main.url(forResource: "default", withExtension: "metallib"),
           let data = try? Data(contentsOf: url) {
            warp = try? CIKernel(functionName: "spatialWarp", fromMetalLibraryData: data)
        } else {
            warp = nil
        }
    }

    /// - Parameter tilt: -1...1 on each axis.
    func compose(_ layers: SceneLayers, style: ComicStyle?, tilt: CGPoint, zoom: CGFloat = 1) -> CIImage {
        let ext = layers.extent
        let amp = layers.maxOffset
        let offset = CGPoint(x: tilt.x * amp, y: tilt.y * amp)
        let source = style.flatMap { layers.background(for: $0) } ?? layers.background

        let background: CIImage
        if let warp,
           let out = warp.apply(extent: ext,
                                roiCallback: { _, rect in rect.insetBy(dx: -amp * 1.5, dy: -amp * 1.5) },
                                arguments: [source.clampedToExtent(),
                                            layers.depth.clampedToExtent(),
                                            CIVector(x: offset.x, y: offset.y),
                                            NSNumber(value: Double(focus))]) {
            background = out
        } else {
            // Fallback without the kernel: a flat background layer shift.
            background = source.clampedToExtent()
                .transformed(by: CGAffineTransform(translationX: -offset.x * focus, y: -offset.y * focus))
                .cropped(to: ext)
        }

        let subject = layers.subject.transformed(by: CGAffineTransform(translationX: offset.x * (1 - focus),
                                                                       y: offset.y * (1 - focus)))
        let k = overscan * zoom
        let center = CGPoint(x: ext.midX, y: ext.midY)
        let zoomTransform = CGAffineTransform(translationX: -center.x, y: -center.y)
            .concatenating(CGAffineTransform(scaleX: k, y: k))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y))

        return subject.composited(over: background)
            .transformed(by: zoomTransform)
            .cropped(to: ext)
    }

    /// Scales and positions the scene into an output of `size` pixels.
    /// - Parameters:
    ///   - fill: true crops to fill (exports, preview card), false letterboxes.
    ///   - center: point of the image (0...1, y up) to keep centered, clamped so no blank shows.
    static func frame(_ image: CIImage, in size: CGSize, fill: Bool = true,
                      center: CGPoint = CGPoint(x: 0.5, y: 0.5), zoom: CGFloat = 1,
                      highQuality: Bool = false) -> CIImage {
        let ext = image.extent
        var s = fill ? max(size.width / ext.width, size.height / ext.height)
                     : min(size.width / ext.width, size.height / ext.height)
        s *= zoom

        var source = image.atOrigin
        var scaleTransform = CGAffineTransform(scaleX: s, y: s)
        if highQuality && s < 1 {
            let f = CIFilter.lanczosScaleTransform()
            f.inputImage = source.clampedToExtent()
            f.scale = Float(s)
            f.aspectRatio = 1
            source = (f.outputImage ?? source)
                .cropped(to: CGRect(x: 0, y: 0, width: ext.width * s, height: ext.height * s))
            scaleTransform = .identity
        }

        let w = ext.width * s, h = ext.height * s
        var tx = size.width / 2 - center.x * w
        var ty = size.height / 2 - center.y * h
        tx = w >= size.width ? min(0, max(size.width - w, tx)) : (size.width - w) / 2
        ty = h >= size.height ? min(0, max(size.height - h, ty)) : (size.height - h) / 2

        return source
            .transformed(by: scaleTransform.concatenating(CGAffineTransform(translationX: tx, y: ty)))
            .cropped(to: CGRect(origin: .zero, size: size))
    }
}

/// Smooth, seamlessly looping camera sway (a gentle figure-eight).
enum LoopMotion {
    static func tilt(at cycles: Double) -> CGPoint {
        let theta = cycles * 2 * .pi
        return CGPoint(x: sin(theta), y: 0.4 * sin(2 * theta))
    }
}
