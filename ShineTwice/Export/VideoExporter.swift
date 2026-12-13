import AVFoundation
import CoreImage

enum ExportFormat: String, Identifiable {
    case reel, post

    var id: String { rawValue }

    /// Instagram's recommended sizes: Reels 9:16 at 1080×1920, feed posts 4:5 at 1080×1350.
    var size: CGSize {
        switch self {
        case .reel: return CGSize(width: 1080, height: 1920)
        case .post: return CGSize(width: 1080, height: 1350)
        }
    }

    /// Short, seamless loops: Instagram replays them, and every replay counts as a view.
    /// Reel: 8 s (two slow sways). Post: 6 s (two quicker sways) so it reads at a glance in the feed.
    var duration: Double {
        switch self {
        case .reel: return 8
        case .post: return 6
        }
    }

    /// Full sways per video. Whole numbers keep the loop seamless.
    var cycles: Double { 2 }

    var title: String { self == .reel ? "Instagram Reel" : "Instagram Post" }
    var shortTitle: String { self == .reel ? "Reel" : "Post" }
    var detail: String {
        switch self {
        case .reel: return "9:16 · 1080×1920 · 8 s seamless loop"
        case .post: return "4:5 · 1080×1350 · 6 s seamless loop"
        }
    }
}

enum VideoExporter {
    enum Failure: LocalizedError {
        case failed
        var errorDescription: String? { "The video couldn't be created. Please try again." }
    }

    static let fps: Int32 = 30

    static func export(scene: SpatialScene, style: ComicStyle?, format: ExportFormat,
                       progress: @escaping (Double) -> Void) async throws -> URL {
        let size = format.size
        let frameCount = Int(format.duration * Double(fps))
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShineTwice-\(format.rawValue)-\(Int(Date().timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: url)

        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 12_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: Int(fps),
                AVVideoMaxKeyFrameIntervalKey: Int(fps)
            ],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ]
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height),
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()
        ])
        guard writer.canAdd(input) else { throw Failure.failed }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? Failure.failed }
        writer.startSession(atSourceTime: .zero)

        let ctx = RenderContext.shared
        let renderer = SpatialRenderer.shared
        let bounds = CGRect(origin: .zero, size: size)

        for i in 0..<frameCount {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 2_000_000)
            }
            guard let pool = adaptor.pixelBufferPool else { throw writer.error ?? Failure.failed }
            var pixelBuffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer)
            guard let pixelBuffer else { throw Failure.failed }

            // t runs 0..<1 over the video; every motion term is periodic so the loop is seamless.
            let t = Double(i) / Double(frameCount)
            let tilt = LoopMotion.tilt(at: t * format.cycles)
            let zoom = 1 + 0.05 * (1 - cos(2 * .pi * t)) / 2

            let composed = renderer.compose(scene.full, style: style, tilt: tilt, zoom: zoom)
            let framed = SpatialRenderer.frame(composed, in: size, fill: true,
                                               center: scene.subjectCenter, highQuality: true)
            ctx.ci.render(framed, to: pixelBuffer, bounds: bounds, colorSpace: ctx.srgb)

            let time = CMTime(value: CMTimeValue(i), timescale: fps)
            guard adaptor.append(pixelBuffer, withPresentationTime: time) else {
                throw writer.error ?? Failure.failed
            }
            progress(Double(i + 1) / Double(frameCount))
        }

        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Failure.failed }
        return url
    }
}
