import SwiftUI

/// The finished 3D photo, with the Style, Reel and Post buttons.
struct EditorView: View {
    @EnvironmentObject private var model: AppModel
    @State private var cardSize: CGSize = .zero
    @State private var baseZoom: CGFloat = 1
    @State private var panStart: CGPoint?
    @State private var introGlow = true
    @State private var showStyles = false

    var body: some View {
        VStack(spacing: 0) {
            TopBar {
                Button {
                    model.reset()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Theme.pill))
                }
                .accessibilityLabel("New photo")
            }

            Spacer(minLength: 0)

            if let scene = model.scene {
                card(scene)
                    .padding(.horizontal, 20)
                Text("Tilt your phone or drag to explore · pinch to zoom")
                    .font(Theme.body(13))
                    .foregroundStyle(.secondary)
                    .padding(.top, 14)
                if !scene.hasSubject {
                    Text("No clear subject found, so the whole photo gets depth.")
                        .font(Theme.body(12))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 4)
                }
            }

            Spacer(minLength: 0)
            if showStyles {
                stylePicker
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            actions
                .padding(.bottom, 16)
        }
        .overlay(alignment: .bottom) { exportBanner }
        .sheet(item: $model.exportedVideo) { video in
            ExportSheet(video: video)
                .presentationDetents([.large])
        }
        .onAppear { model.preview.startMotion() }
        .onDisappear { model.preview.stopMotion() }
    }

    private func card(_ scene: SpatialScene) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return SpatialPreview(controller: model.preview)
            .aspectRatio(scene.aspectRatio, contentMode: .fit)
            .overlay {
                if introGlow, let glow = model.subjectGlow {
                    SubjectGlow(mask: glow).transition(.opacity)
                }
            }
            .clipShape(shape)
            .overlay {
                if introGlow { EdgeGlow(cornerRadius: 28).transition(.opacity) }
            }
            .shadow(color: .black.opacity(0.10), radius: 20, y: 8)
            .background(GeometryReader { geo in
                Color.clear
                    .onAppear { cardSize = geo.size }
                    .onChange(of: geo.size) { _, size in cardSize = size }
            })
            .contentShape(shape)
            .gesture(dragGesture)
            .simultaneousGesture(zoomGesture)
            .onTapGesture(count: 2) {
                model.preview.resetView()
                baseZoom = 1
            }
            .task {
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                withAnimation(.easeOut(duration: 0.8)) { introGlow = false }
            }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                let preview = model.preview
                if preview.zoom > 1.01, cardSize.width > 0 {
                    // Pan around the zoomed photo.
                    let start = panStart ?? preview.center
                    if panStart == nil { panStart = start }
                    let half = 0.5 / preview.zoom
                    let x = start.x - value.translation.width / (cardSize.width * preview.zoom)
                    let y = start.y + value.translation.height / (cardSize.height * preview.zoom)
                    preview.center = CGPoint(x: min(max(x, half), 1 - half),
                                             y: min(max(y, half), 1 - half))
                } else {
                    // Tilt the 3D scene by hand.
                    preview.dragTilt = CGPoint(x: clamp(value.translation.width / 120),
                                               y: clamp(-value.translation.height / 120))
                }
            }
            .onEnded { _ in
                model.preview.dragTilt = nil
                panStart = nil
            }
    }

    private var zoomGesture: some Gesture {
        MagnificationGesture()
            .onChanged { scale in
                model.preview.zoom = min(max(baseZoom * scale, 1), 6)
            }
            .onEnded { _ in
                baseZoom = model.preview.zoom
                if baseZoom <= 1.01 { model.preview.center = CGPoint(x: 0.5, y: 0.5) }
            }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.35)) { showStyles.toggle() }
            } label: {
                Label(model.style?.title ?? "Comic", systemImage: "theatermask.and.paintbrush")
                    .lineLimit(1)
            }
            .buttonStyle(PillButtonStyle(filled: model.style != nil || showStyles))
            .disabled(model.exportingFormat != nil)

            Button {
                Task { await model.export(.reel) }
            } label: {
                Label("Reel", systemImage: "play.rectangle")
            }
            .buttonStyle(PillButtonStyle())
            .disabled(model.exportingFormat != nil)

            Button {
                Task { await model.export(.post) }
            } label: {
                Label("Post", systemImage: "rectangle.portrait")
            }
            .buttonStyle(PillButtonStyle())
            .disabled(model.exportingFormat != nil)
        }
    }

    /// Horizontal row of style chips: Original plus each comic style.
    private var stylePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                styleChip(title: "Original", swatch: [], style: nil)
                ForEach(ComicStyle.allCases) { style in
                    styleChip(title: style.title, swatch: style.swatch, style: style)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func styleChip(title: String, swatch: [Color], style: ComicStyle?) -> some View {
        let selected = model.style == style
        return Button {
            Task { await model.setStyle(style) }
        } label: {
            HStack(spacing: 8) {
                if model.styleBusy == style && style != nil {
                    ProgressView().controlSize(.small).tint(Theme.pink)
                } else if !swatch.isEmpty {
                    HStack(spacing: -5) {
                        ForEach(swatch.indices, id: \.self) { i in
                            Circle().fill(swatch[i])
                                .frame(width: 14, height: 14)
                                .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        }
                    }
                } else {
                    Image(systemName: "photo")
                }
                Text(title)
            }
            .font(Theme.body(14, weight: .semibold))
            .foregroundStyle(selected ? Color.white : Theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Capsule().fill(selected ? Theme.ink : Theme.pill))
        }
        .buttonStyle(.plain)
        .disabled(model.styleBusy != nil || model.exportingFormat != nil)
    }

    @ViewBuilder private var exportBanner: some View {
        if let format = model.exportingFormat {
            VStack(alignment: .leading, spacing: 8) {
                Text("Creating your \(format.shortTitle)… \(Int(model.exportProgress * 100))%")
                    .font(Theme.body(14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                ProgressView(value: model.exportProgress)
                    .tint(Theme.pink)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.white))
            .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
            .padding(.horizontal, 24)
            .padding(.bottom, 80)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func clamp(_ v: CGFloat) -> CGFloat { min(max(v, -1), 1) }
}
