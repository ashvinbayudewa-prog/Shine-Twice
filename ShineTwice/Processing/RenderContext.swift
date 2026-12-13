import CoreImage
import CoreImage.CIFilterBuiltins
import Metal

/// One shared GPU-backed Core Image context for processing, preview and export.
final class RenderContext {
    static let shared = RenderContext()

    let device: MTLDevice
    let ci: CIContext
    let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    let gray = CGColorSpace(name: CGColorSpace.linearGray)!

    private init() {
        guard let device = MTLCreateSystemDefaultDevice() else {
            fatalError("Metal is required")
        }
        self.device = device
        self.ci = CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
    }

    /// Renders a filter graph once into a bitmap so it isn't recomputed every frame.
    func materialize(_ image: CIImage, gray isGray: Bool = false) -> CIImage {
        let format: CIFormat = isGray ? .L8 : .RGBA8
        guard let cg = ci.createCGImage(image, from: image.extent, format: format,
                                        colorSpace: isGray ? gray : p3) else { return image }
        return CIImage(cgImage: cg)
    }
}

extension CIImage {
    /// Moves the image so its extent starts at (0, 0).
    var atOrigin: CIImage {
        transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
    }

    /// High-quality resize. The result has an integral extent starting at (0, 0).
    func lanczos(scale: CGFloat) -> CIImage {
        let target = CGRect(x: 0, y: 0,
                            width: (extent.width * scale).rounded(.down),
                            height: (extent.height * scale).rounded(.down))
        let filter = CIFilter.lanczosScaleTransform()
        filter.inputImage = atOrigin
        filter.scale = Float(scale)
        filter.aspectRatio = 1
        return (filter.outputImage ?? self).clampedToExtent().cropped(to: target)
    }

    /// Stretches the image to exactly fill `rect` (used for low-res depth maps).
    func stretched(to rect: CGRect) -> CIImage {
        let base = atOrigin
        let sx = rect.width / base.extent.width
        let sy = rect.height / base.extent.height
        return base.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            .clampedToExtent()
            .cropped(to: rect)
    }

    /// Copies the red channel into RGB and makes it opaque, so any single-channel
    /// buffer behaves as a plain grayscale mask.
    var grayFromRed: CIImage {
        applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputBVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)
        ])
    }

    /// Keeps this image where `mask` is white and makes it transparent elsewhere.
    func masked(by mask: CIImage) -> CIImage {
        applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: CIImage.empty(),
            kCIInputMaskImageKey: mask
        ]).cropped(to: extent)
    }
}
