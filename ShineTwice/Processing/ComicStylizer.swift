import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// 0xRRGGBB to sRGB 0...1.
private func rgb(_ v: Int) -> SIMD3<Float> {
    SIMD3(Float((v >> 16) & 0xFF), Float((v >> 8) & 0xFF), Float(v & 0xFF)) / 255
}

/// The background styles, modeled on the reference images.
/// The subject always stays photographic; only the background is restyled.
enum ComicStyle: String, CaseIterable, Identifiable {
    case popArt, vintageHalftone, clearLine, vintageComic, ink

    var id: String { rawValue }

    var title: String {
        switch self {
        case .popArt: return "Pop Art"
        case .vintageHalftone: return "Vintage Halftone"
        case .clearLine: return "Clear Line"
        case .vintageComic: return "Vintage Comic"
        case .ink: return "Ink"
        }
    }

    /// Three colors for the style chip.
    var swatch: [Color] {
        let colors = recipe.palette.count >= 5
            ? [recipe.palette[1], recipe.palette[3], recipe.palette[4]]
            : [recipe.paper, rgb(0x8A8580), recipe.ink]
        return colors.map { Color(red: Double($0.x), green: Double($0.y), blue: Double($0.z)) }
    }

    var recipe: ComicRecipe {
        switch self {
        case .popArt:
            // Warm yellows, brick red and sky blue, bold outlines, big visible dots.
            return ComicRecipe(
                palette: [0xF6E3C2, 0xE9B949, 0xE08A4F, 0xC8452F, 0x8FB8D8, 0x5D86A8,
                          0x7F9A62, 0x4F6B3A, 0xB9A27F, 0x2A2622].map(rgb),
                paletteSoftness: 0.10, paletteMix: 0.85,
                saturation: 1.3, contrast: 1.15, brightness: 0.02, flatten: 8,
                lineThreshold: 0.10, lineWeight: 1.4, ink: rgb(0x221E1A),
                dotsPerLongEdge: 110, dotAmount: 0.45,
                paper: rgb(0xFBF0DC), grain: 0.05, aging: 0)
        case .vintageHalftone:
            // Muted cream, sage and terracotta, thick outlines, fine dots in the shadows.
            return ComicRecipe(
                palette: [0xF3DCB3, 0xE8C79A, 0x9BB39A, 0xD9826A, 0x6F8F7A, 0xB35A46,
                          0xD9B36A, 0xB99E75, 0x3A3E48, 0x27221D].map(rgb),
                paletteSoftness: 0.09, paletteMix: 0.9,
                saturation: 0.85, contrast: 1.05, brightness: 0.02, flatten: 10,
                lineThreshold: 0.10, lineWeight: 1.8, ink: rgb(0x27221D),
                dotsPerLongEdge: 160, dotAmount: 0.30,
                paper: rgb(0xF4DCB2), grain: 0.06, aging: 0.25)
        case .clearLine:
            // Ligne claire: thin even outlines, soft flat colors, no dots.
            return ComicRecipe(
                palette: [0xECE2CF, 0xD9B491, 0xC99B7A, 0x8FB2C8, 0x91A37F, 0x6F94AB,
                          0x5F7A5A, 0xA9A9A2, 0x7C7468, 0x4B514E].map(rgb),
                paletteSoftness: 0.08, paletteMix: 0.8,
                saturation: 1.05, contrast: 1.0, brightness: 0.03, flatten: 12,
                lineThreshold: 0.14, lineWeight: 0.8, ink: rgb(0x2E2C2A),
                dotsPerLongEdge: 0, dotAmount: 0,
                paper: rgb(0xF3ECE0), grain: 0.04, aging: 0)
        case .vintageComic:
            // Old print: faded colors, yellowed paper, grain, specks and darker corners.
            return ComicRecipe(
                palette: [0xE2C79C, 0xCC9E75, 0xC56F50, 0x87A7BE, 0xA39E87, 0x8B8A5E,
                          0x6D7D5A, 0x8F6E55, 0x5A5349, 0x3B342D].map(rgb),
                paletteSoftness: 0.10, paletteMix: 0.85,
                saturation: 0.8, contrast: 1.05, brightness: 0.0, flatten: 8,
                lineThreshold: 0.12, lineWeight: 1.0, ink: rgb(0x3B342D),
                dotsPerLongEdge: 200, dotAmount: 0.25,
                paper: rgb(0xE8CFA3), grain: 0.12, aging: 0.7)
        case .ink:
            // Black ink drawing with cross-hatched shading on warm gray paper.
            return ComicRecipe(
                palette: [], paletteSoftness: 0, paletteMix: 0,
                saturation: 0, contrast: 1.2, brightness: 0.05, flatten: 6,
                lineThreshold: 0.08, lineWeight: 0.9, ink: rgb(0x2B2926),
                dotsPerLongEdge: 260, dotAmount: 0.8,
                paper: rgb(0xE7DCCF), grain: 0.05, aging: 0, monochrome: true)
        }
    }
}

/// Everything that defines a style. Pixel sizes are for a 2048 px image and scale with it.
struct ComicRecipe {
    var palette: [SIMD3<Float>]      // sRGB colors the background is pulled toward
    var paletteSoftness: Float       // higher = smoother blending between palette colors
    var paletteMix: Float            // 0 = keep photo colors, 1 = palette only
    var saturation: Float
    var contrast: Float
    var brightness: Float
    var flatten: CGFloat             // how much detail is smoothed into flat shapes
    var lineThreshold: Float         // lower = more ink lines
    var lineWeight: CGFloat          // outline thickness
    var ink: SIMD3<Float>
    var dotsPerLongEdge: CGFloat     // halftone dot size (0 = no dots); hatching size for Ink
    var dotAmount: CGFloat           // halftone or hatching strength
    var paper: SIMD3<Float>
    var grain: CGFloat               // paper grain
    var aging: CGFloat               // sepia, specks and vignette for an old printed look
    var monochrome: Bool = false
}

enum ComicStylizer {
    static func apply(_ image: CIImage, style: ComicStyle) -> CIImage {
        let r = style.recipe
        let ext = image.extent
        let long = max(ext.width, ext.height)
        let scale = min(1, 2048 / long)
        let src = scale < 1 ? image.lanczos(scale: scale) : image
        let work = src.extent
        let workLong = max(work.width, work.height)
        let unit = workLong / 2048

        // 1. Flatten detail into shapes while keeping edges crisp.
        let small = src.lanczos(scale: 1 / r.flatten)
        let flat = src.applyingFilter("CIEdgePreserveUpsampleFilter", parameters: [
            "inputSmallImage": small,
            "inputSpatialSigma": 3,
            "inputLumaSigma": 0.15
        ]).cropped(to: work)

        let toned = flat.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: r.saturation,
            kCIInputContrastKey: r.contrast,
            kCIInputBrightnessKey: r.brightness
        ])

        var base: CIImage
        if r.monochrome {
            // 2a. Ink: cross-hatching where it's dark, paper where it's light.
            let hatch = toned.applyingFilter("CIHatchedScreen", parameters: [
                kCIInputCenterKey: CIVector(x: 0, y: 0),
                kCIInputAngleKey: 0.6,
                kCIInputWidthKey: max(3, workLong / r.dotsPerLongEdge),
                kCIInputSharpnessKey: 0.6
            ]).cropped(to: work)
            let lifted = toned.applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: 0.15])
            base = fade(hatch, amount: r.dotAmount)
                .applyingFilter("CIMultiplyBlendMode", parameters: [kCIInputBackgroundImageKey: lifted])
                .applyingFilter("CIFalseColor", parameters: [
                    "inputColor0": ciColor(r.ink),
                    "inputColor1": ciColor(r.paper)
                ])
        } else {
            // 2b. Pull colors toward the style's palette.
            let mapped = toned.applyingFilter("CIColorCubeWithColorSpace", parameters: [
                "inputCubeDimension": 32,
                "inputCubeData": cubeData(palette: r.palette, softness: r.paletteSoftness),
                "inputColorSpace": RenderContext.shared.srgb
            ])
            base = r.paletteMix >= 1 ? mapped : toned.applyingFilter("CIDissolveTransition", parameters: [
                kCIInputTargetImageKey: mapped,
                kCIInputTimeKey: r.paletteMix
            ])

            // 3. Halftone dots: bigger in darker areas, as in printed comics.
            if r.dotsPerLongEdge > 0, r.dotAmount > 0 {
                let dots = toned.applyingFilter("CIDotScreen", parameters: [
                    kCIInputCenterKey: CIVector(x: 0, y: 0),
                    kCIInputAngleKey: 0.785,
                    kCIInputWidthKey: max(3, workLong / r.dotsPerLongEdge),
                    kCIInputSharpnessKey: 0.7
                ]).cropped(to: work)
                base = fade(dots, amount: r.dotAmount)
                    .applyingFilter("CIMultiplyBlendMode", parameters: [kCIInputBackgroundImageKey: base])
            }
            base = base.applyingFilter("CIMultiplyBlendMode", parameters: [
                kCIInputBackgroundImageKey: CIImage(color: ciColor(r.paper)).cropped(to: work)
            ])
        }

        // 4. Ink outlines.
        let lines = flat.applyingFilter("CILineOverlay", parameters: [
            "inputNRNoiseLevel": 0.06,
            "inputNRSharpness": 0.7,
            "inputEdgeIntensity": 1.2,
            "inputThreshold": r.lineThreshold,
            "inputContrast": 60
        ]).cropped(to: work)
        var lineMask = lines.composited(over: CIImage(color: .white).cropped(to: work))
        let radius = r.lineWeight * unit
        if radius >= 0.5 {
            lineMask = lineMask.applyingFilter("CIMorphologyMinimum", parameters: [kCIInputRadiusKey: radius]).cropped(to: work)
        }
        let inkLines = lineMask.applyingFilter("CIFalseColor", parameters: [
            "inputColor0": ciColor(r.ink),
            "inputColor1": CIColor.white
        ])
        var out = inkLines.applyingFilter("CIMultiplyBlendMode", parameters: [kCIInputBackgroundImageKey: base])

        // 5. Paper grain.
        if r.grain > 0 {
            out = fade(noise(in: work, seed: 0, size: 1), amount: r.grain)
                .applyingFilter("CIMultiplyBlendMode", parameters: [kCIInputBackgroundImageKey: out])
        }

        // 6. Old print: warm tone, dark specks and darker corners.
        if r.aging > 0 {
            out = out.applyingFilter("CISepiaTone", parameters: [kCIInputIntensityKey: 0.3 * r.aging])
            let specks = noise(in: work, seed: 1, size: 2.5 * max(1, unit))
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 40, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 40, y: 0, z: 0, w: 0),
                    "inputBVector": CIVector(x: 40, y: 0, z: 0, w: 0),
                    "inputBiasVector": CIVector(x: -39, y: -39, z: -39, w: 0)
                ])
                .applyingFilter("CIColorClamp", parameters: [:])
                .applyingFilter("CIColorInvert", parameters: [:])
            out = fade(specks, amount: 0.5 * r.aging)
                .applyingFilter("CIMultiplyBlendMode", parameters: [kCIInputBackgroundImageKey: out])
                .applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 0.8 * r.aging, kCIInputRadiusKey: 1.6])
        }

        out = out.cropped(to: work)
        return scale < 1 ? out.stretched(to: ext) : out
    }

    /// Softens a black-and-white texture: 1 - amount * (1 - texture).
    private static func fade(_ texture: CIImage, amount: CGFloat) -> CIImage {
        texture.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: amount, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: amount, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: amount, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 1 - amount, y: 1 - amount, z: 1 - amount, w: 1)
        ])
    }

    /// Gray random noise, 0...1, with grains `size` pixels wide.
    private static func noise(in rect: CGRect, seed: CGFloat, size: CGFloat) -> CIImage {
        let random = CIFilter.randomGenerator().outputImage ?? CIImage(color: .gray)
        return random
            .transformed(by: CGAffineTransform(translationX: seed * 997, y: seed * 491))
            .transformed(by: CGAffineTransform(scaleX: size, y: size))
            .grayFromRed
            .cropped(to: rect)
    }

    private static func ciColor(_ c: SIMD3<Float>) -> CIColor {
        let r = CGFloat(c.x), g = CGFloat(c.y), b = CGFloat(c.z)
        return CIColor(red: r, green: g, blue: b, colorSpace: RenderContext.shared.srgb)
            ?? CIColor(red: r, green: g, blue: b)
    }

    /// 32×32×32 color lookup that pulls every color toward its nearest palette colors.
    private static func cubeData(palette: [SIMD3<Float>], softness: Float) -> Data {
        let n = 32
        let s = max(softness, 0.01)
        let inv = 1 / (2 * s * s)
        var data = [Float]()
        data.reserveCapacity(n * n * n * 4)
        for b in 0..<n {
            for g in 0..<n {
                for r in 0..<n {
                    let c = SIMD3<Float>(Float(r), Float(g), Float(b)) / Float(n - 1)
                    let distances = palette.map { p -> Float in
                        let d = c - p
                        return (d * d).sum()
                    }
                    let nearest = distances.min() ?? 0
                    var acc = SIMD3<Float>(repeating: 0)
                    var total: Float = 0
                    for (p, d) in zip(palette, distances) {
                        let w = exp(-(d - nearest) * inv)
                        acc += w * p
                        total += w
                    }
                    let out = total > 0 ? acc / total : c
                    data.append(contentsOf: [out.x, out.y, out.z, 1])
                }
            }
        }
        return data.withUnsafeBufferPointer { Data(buffer: $0) }
    }
}
