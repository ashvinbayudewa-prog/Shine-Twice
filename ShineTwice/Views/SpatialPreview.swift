import SwiftUI
import MetalKit
import CoreMotion

/// Live state for the preview: scene, motion, zoom and pan. Read every frame by the Metal view.
final class PreviewController {
    var scene: SpatialScene?
    var style: ComicStyle?
    var zoom: CGFloat = 1
    /// Center of the visible area, 0...1 with y up.
    var center = CGPoint(x: 0.5, y: 0.5)
    /// Set while the user drags a finger to tilt the scene by hand.
    var dragTilt: CGPoint?

    private let motion = CMMotionManager()
    private var reference: CMAttitude?
    private var smoothed = CGPoint.zero
    private let started = Date()

    func startMotion() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 60
        motion.startDeviceMotionUpdates()
        reference = nil
    }

    func stopMotion() {
        motion.stopDeviceMotionUpdates()
        reference = nil
    }

    func resetView() {
        zoom = 1
        center = CGPoint(x: 0.5, y: 0.5)
        reference = nil
    }

    /// Current tilt in -1...1, smoothed. Uses the finger, then the gyroscope, then a gentle auto sway.
    func currentTilt() -> CGPoint {
        let target: CGPoint
        if let drag = dragTilt {
            target = drag
        } else if let attitude = motion.deviceMotion?.attitude.copy() as? CMAttitude {
            if reference == nil { reference = attitude.copy() as? CMAttitude }
            if let reference { attitude.multiply(byInverseOf: reference) }
            target = CGPoint(x: clamp(attitude.roll / 0.35), y: clamp(attitude.pitch / 0.35))
        } else {
            target = LoopMotion.tilt(at: Date().timeIntervalSince(started) / 6)
        }
        smoothed.x += (target.x - smoothed.x) * 0.15
        smoothed.y += (target.y - smoothed.y) * 0.15
        return smoothed
    }

    private func clamp(_ v: Double) -> CGFloat { CGFloat(min(max(v, -1), 1)) }
}

/// Metal-backed view that redraws the 3D scene at 60 fps.
struct SpatialPreview: UIViewRepresentable {
    let controller: PreviewController

    func makeCoordinator() -> Coordinator { Coordinator(controller: controller) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: RenderContext.shared.device)
        view.framebufferOnly = false
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 60
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        view.clearColor = MTLClearColor(red: 1, green: 1, blue: 1, alpha: 1)
        view.backgroundColor = .white
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {}

    final class Coordinator: NSObject, MTKViewDelegate {
        let controller: PreviewController
        let queue: MTLCommandQueue

        init(controller: PreviewController) {
            self.controller = controller
            self.queue = RenderContext.shared.device.makeCommandQueue()!
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard let drawable = view.currentDrawable,
                  let buffer = queue.makeCommandBuffer() else { return }
            let size = view.drawableSize
            let rect = CGRect(origin: .zero, size: size)
            var image = CIImage(color: .white).cropped(to: rect)

            if let scene = controller.scene {
                // Screen-sized layers normally; full-resolution layers once zoomed in.
                let layers = controller.zoom > 1.25 ? scene.full : scene.preview
                let composed = SpatialRenderer.shared.compose(layers,
                                                              style: controller.style,
                                                              tilt: controller.currentTilt())
                let framed = SpatialRenderer.frame(composed, in: size, fill: true,
                                                   center: controller.center, zoom: controller.zoom)
                image = framed.composited(over: image)
            }

            RenderContext.shared.ci.render(image, to: drawable.texture, commandBuffer: buffer,
                                           bounds: rect, colorSpace: RenderContext.shared.srgb)
            buffer.present(drawable)
            buffer.commit()
        }
    }
}
