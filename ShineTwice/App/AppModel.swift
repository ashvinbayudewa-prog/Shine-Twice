import SwiftUI
import PhotosUI

struct ExportedVideo: Identifiable {
    let id = UUID()
    let url: URL
    let format: ExportFormat
}

@MainActor
final class AppModel: ObservableObject {
    enum Phase { case home, processing, ready }

    @Published var phase: Phase = .home
    @Published var previewImage: UIImage?
    @Published var subjectGlow: UIImage?
    @Published var stageText = ""
    @Published var scene: SpatialScene?
    /// Background style; nil = original photo.
    @Published var style: ComicStyle?
    @Published var styleBusy: ComicStyle?
    @Published var exportingFormat: ExportFormat?
    @Published var exportProgress: Double = 0
    @Published var exportedVideo: ExportedVideo?
    @Published var errorMessage: String?

    /// Live state read by the Metal preview every frame.
    let preview = PreviewController()

    func load(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                errorMessage = "That photo couldn't be opened."
                return
            }
            await process(data)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func process(_ data: Data) async {
        scene = nil
        style = nil
        subjectGlow = nil
        previewImage = nil
        stageText = "Opening photo…"
        withAnimation(.easeInOut(duration: 0.3)) { phase = .processing }

        do {
            let result = try await SpatialProcessor.process(data: data) { [weak self] event in
                Task { @MainActor in self?.handle(event) }
            }
            scene = result
            preview.scene = result
            preview.style = nil
            preview.resetView()
            withAnimation(.easeInOut(duration: 0.5)) { phase = .ready }
        } catch {
            errorMessage = error.localizedDescription
            phase = .home
        }
    }

    private func handle(_ event: SpatialProcessor.Event) {
        switch event {
        case .stage(let text):
            stageText = text
        case .preview(let image):
            previewImage = image
        case .subject(let image):
            withAnimation(.easeInOut(duration: 0.6)) { subjectGlow = image }
        }
    }

    func setStyle(_ newStyle: ComicStyle?) async {
        guard let scene, styleBusy == nil else { return }
        if let newStyle, !scene.isReady(newStyle) {
            styleBusy = newStyle
            await scene.prepare(newStyle)
            styleBusy = nil
        }
        style = newStyle
        preview.style = newStyle
    }

    func export(_ format: ExportFormat) async {
        guard let scene, exportingFormat == nil else { return }
        exportingFormat = format
        exportProgress = 0
        do {
            let url = try await VideoExporter.export(scene: scene, style: style, format: format) { [weak self] value in
                Task { @MainActor in self?.exportProgress = value }
            }
            exportedVideo = ExportedVideo(url: url, format: format)
        } catch {
            errorMessage = error.localizedDescription
        }
        exportingFormat = nil
    }

    func reset() {
        preview.scene = nil
        preview.style = nil
        scene = nil
        style = nil
        subjectGlow = nil
        previewImage = nil
        withAnimation(.easeInOut(duration: 0.3)) { phase = .home }
    }
}
