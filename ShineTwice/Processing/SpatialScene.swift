import CoreImage
import UIKit

/// All the layers needed to draw the 3D scene at one resolution.
final class SceneLayers: @unchecked Sendable {
    let extent: CGRect
    /// The cut-out subject (transparent everywhere else).
    let subject: CIImage
    /// The photo with the subject removed and the hole filled in, so nothing is blank when layers move.
    let background: CIImage
    /// Grayscale depth, 0 = far, 1 = near.
    let depth: CIImage
    private var styled: [ComicStyle: CIImage] = [:]
    private let lock = NSLock()

    /// Styled version of `background`, once it has been built.
    func background(for style: ComicStyle) -> CIImage? {
        lock.lock(); defer { lock.unlock() }
        return styled[style]
    }

    func setBackground(_ image: CIImage, for style: ComicStyle) {
        lock.lock(); defer { lock.unlock() }
        styled[style] = image
    }

    /// Largest parallax shift in pixels for a full tilt.
    var maxOffset: CGFloat { max(extent.width, extent.height) * 0.03 }

    init(extent: CGRect, subject: CIImage, background: CIImage, depth: CIImage) {
        self.extent = extent
        self.subject = subject
        self.background = background
        self.depth = depth
    }

    func scaled(by scale: CGFloat) -> SceneLayers {
        let ctx = RenderContext.shared
        let bg = ctx.materialize(background.lanczos(scale: scale))
        let rect = bg.extent
        return SceneLayers(extent: rect,
                           subject: ctx.materialize(subject.lanczos(scale: scale)),
                           background: bg,
                           depth: ctx.materialize(depth.stretched(to: rect), gray: true))
    }
}

final class SpatialScene: @unchecked Sendable {
    /// Full resolution (up to 4096 px), used when zoomed in and for export.
    let full: SceneLayers
    /// Screen-sized copy for smooth 60 fps preview.
    let preview: SceneLayers
    /// Center of the subject, 0...1 in Core Image coordinates (y up). Used to frame exports.
    let subjectCenter: CGPoint
    let hasSubject: Bool

    var aspectRatio: CGFloat { full.extent.width / full.extent.height }

    init(full: SceneLayers, preview: SceneLayers, subjectCenter: CGPoint, hasSubject: Bool) {
        self.full = full
        self.preview = preview
        self.subjectCenter = subjectCenter
        self.hasSubject = hasSubject
    }

    func isReady(_ style: ComicStyle) -> Bool {
        preview.background(for: style) != nil
    }

    /// Builds a style once; switching back to it later is instant.
    func prepare(_ style: ComicStyle) async {
        if isReady(style) { return }
        await Task.detached(priority: .userInitiated) { [self] in
            let ctx = RenderContext.shared
            let fullStyled = ctx.materialize(ComicStylizer.apply(full.background, style: style))
            full.setBackground(fullStyled, for: style)
            if preview !== full {
                let scale = preview.extent.width / full.extent.width
                preview.setBackground(ctx.materialize(fullStyled.lanczos(scale: scale).cropped(to: preview.extent)),
                                      for: style)
            }
        }.value
    }
}
