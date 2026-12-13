import SwiftUI
import PhotosUI

struct ContentView: View {
    @StateObject private var model = AppModel()

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            switch model.phase {
            case .home:
                HomeView().transition(.opacity)
            case .processing:
                ProcessingView().transition(.opacity)
            case .ready:
                EditorView().transition(.opacity)
            }
        }
        .environmentObject(model)
        .preferredColorScheme(.light)
        .alert("Something went wrong",
               isPresented: Binding(get: { model.errorMessage != nil },
                                    set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

/// Home page: just the logo, the name and one upload button.
struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var item: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            LogoMark(size: 96)
                .padding(.bottom, 20)
            Text("Shine Twice")
                .font(Theme.title(46))
                .foregroundStyle(Theme.ink)
            Text("Turn any photo into a living 3D moment")
                .font(Theme.body(17))
                .foregroundStyle(.secondary)
                .padding(.top, 6)

            PhotosPicker(selection: $item, matching: .images) {
                HStack(spacing: 12) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .foregroundStyle(Theme.pink)
                    Text("Upload a photo")
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Image(systemName: "sparkles")
                        .foregroundStyle(Theme.pink)
                }
                .font(Theme.body(17, weight: .semibold))
                .padding(.horizontal, 22)
                .frame(height: 56)
                .frame(maxWidth: 440)
                .background(Capsule().fill(Color.white))
                .overlay(Capsule().stroke(Color.black.opacity(0.08)))
                .shadow(color: .black.opacity(0.08), radius: 14, y: 4)
            }
            .padding(.horizontal, 28)
            .padding(.top, 36)

            HStack(spacing: 8) {
                chip("Spatial 3D")
                chip("Comic")
                chip("Reels & Posts")
            }
            .padding(.top, 18)

            Spacer()
            Spacer()
            Text("Your photos are processed on this device")
                .font(Theme.body(12))
                .foregroundStyle(.tertiary)
                .padding(.bottom, 12)
        }
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            item = nil
            Task { await model.load(newItem) }
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(Theme.body(13, weight: .semibold))
            .foregroundStyle(Theme.ink.opacity(0.7))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(Theme.pill))
    }
}

/// Shown while the subject and depth are being detected.
struct ProcessingView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            TopBar { EmptyView() }
            Spacer(minLength: 0)
            Group {
                if let image = model.previewImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .overlay { PinkShadows() }
                        .overlay {
                            if let glow = model.subjectGlow {
                                SubjectGlow(mask: glow).transition(.opacity)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .overlay { EdgeGlow(cornerRadius: 28) }
                } else {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(Theme.pill)
                        .aspectRatio(3 / 4, contentMode: .fit)
                        .overlay { PinkShadows().clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous)) }
                        .overlay { EdgeGlow(cornerRadius: 28) }
                }
            }
            .padding(.horizontal, 24)
            ShimmerText(text: model.stageText)
                .padding(.top, 28)
            Spacer(minLength: 0)
        }
    }
}
