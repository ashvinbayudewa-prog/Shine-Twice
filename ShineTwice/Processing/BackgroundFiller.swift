import CoreImage

/// Fills the area behind the subject so the background has no blank hole when the
/// subject moves, even when zoomed in on an iPad.
///
/// Uses multi-scale "normalized convolution": known pixels are blurred at growing radii
/// and divided by the blurred coverage, then the finest level that has data wins.
enum BackgroundFiller {
    /// - Parameters:
    ///   - image: the photo (or depth map).
    ///   - hole: grayscale, white where pixels must be replaced.
    static func fill(_ image: CIImage, hole: CIImage, workingLongEdge: CGFloat = 1024) -> CIImage {
        let ext = image.extent
        let long = max(ext.width, ext.height)
        let scale = min(1, workingLongEdge / long)

        let smallImage = scale < 1 ? image.lanczos(scale: scale) : image
        let smallHole = scale < 1 ? hole.lanczos(scale: scale) : hole
        let work = smallImage.extent

        let known = smallHole.applyingFilter("CIColorInvert", parameters: [:])
        // Premultiply: alpha = how much we trust each pixel (0 inside the hole).
        let weighted = smallImage.masked(by: known)

        var radii: [CGFloat] = []
        var r: CGFloat = 1.5
        let maxRadius = max(work.width, work.height) / 3
        while r < maxRadius { radii.append(r); r *= 2 }

        var filled: CIImage?
        for (index, radius) in radii.reversed().enumerated() {
            let coarsest = index == 0
            let blurred = weighted.clampedToExtent()
                .applyingGaussianBlur(sigma: Double(radius))
                .cropped(to: work)
            let level = blurred
                .applyingFilter("CIUnpremultiply", parameters: [:])
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: coarsest ? 0 : 6),
                    "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: coarsest ? 1 : 0)
                ])
                .applyingFilter("CIColorClamp", parameters: [:])
                .applyingFilter("CIPremultiply", parameters: [:])
            filled = filled.map { level.composited(over: $0) } ?? level
        }

        guard let filled else { return image }
        let upscaled = filled
            .transformed(by: CGAffineTransform(scaleX: ext.width / work.width, y: ext.height / work.height))
            .clampedToExtent()
            .cropped(to: ext)

        // Keep every original pixel outside the hole at full resolution.
        return image.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: upscaled,
            kCIInputMaskImageKey: hole.applyingFilter("CIColorInvert", parameters: [:])
        ]).cropped(to: ext)
    }
}
