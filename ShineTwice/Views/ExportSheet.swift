import SwiftUI
import AVKit
import Photos

/// Plays the exported video on a loop and offers Save and Share (Instagram is in the share sheet).
struct ExportSheet: View {
    let video: ExportedVideo
    @StateObject private var player = LoopingPlayer()
    @State private var saveState: SaveState = .idle

    enum SaveState { case idle, saving, saved, failed }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text(video.format.title)
                    .font(Theme.title(24))
                    .foregroundStyle(Theme.ink)
                Text(video.format.detail)
                    .font(Theme.body(14))
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 24)

            VideoPlayer(player: player.player)
                .aspectRatio(video.format.size.width / video.format.size.height, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .frame(maxHeight: 520)
                .padding(.horizontal, 24)

            HStack(spacing: 12) {
                Button {
                    Task { await save() }
                } label: {
                    Label(saveLabel, systemImage: saveState == .saved ? "checkmark" : "arrow.down.to.line")
                }
                .buttonStyle(PillButtonStyle())
                .disabled(saveState == .saving || saveState == .saved)

                ShareLink(item: video.url) {
                    Label("Share to Instagram", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(PillButtonStyle(filled: true))
            }
            Spacer(minLength: 0)
        }
        .onAppear { player.play(video.url) }
        .onDisappear { player.stop() }
    }

    private var saveLabel: String {
        switch saveState {
        case .idle: return "Save"
        case .saving: return "Saving…"
        case .saved: return "Saved"
        case .failed: return "Try again"
        }
    }

    private func save() async {
        saveState = .saving
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            saveState = .failed
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: video.url)
            }
            saveState = .saved
        } catch {
            saveState = .failed
        }
    }
}

final class LoopingPlayer: ObservableObject {
    let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?

    func play(_ url: URL) {
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        player.isMuted = true
        player.play()
    }

    func stop() {
        player.pause()
        looper = nil
    }
}
