import SwiftUI

/// Soft pink "shadows" that drift over the photo while it's being analyzed.
struct PinkShadows: View {
    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let w = geo.size.width
                let h = geo.size.height
                ZStack {
                    ForEach(0..<5, id: \.self) { i in
                        let d = Double(i)
                        let x = w * (0.5 + 0.38 * cos(t * (0.6 + d * 0.17) + d * 1.3))
                        let y = h * (0.5 + 0.38 * sin(t * (0.5 + d * 0.13) + d * 2.1))
                        Circle()
                            .fill(Theme.glowColors[i])
                            .frame(width: w * 0.7, height: w * 0.7)
                            .position(x: x, y: y)
                            .blur(radius: w * 0.12)
                    }
                }
                .compositingGroup()
                .blendMode(.screen)
                .opacity(0.6)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Rotating pink light around the card's edge, like the glow on iPhone.
struct EdgeGlow: View {
    var cornerRadius: CGFloat = 28

    var body: some View {
        TimelineView(.animation) { timeline in
            let seconds = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4)
            let gradient = AngularGradient(colors: Theme.glowColors, center: .center,
                                           angle: .degrees(seconds * 90))
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            ZStack {
                shape.strokeBorder(gradient, lineWidth: 14).blur(radius: 18)
                shape.strokeBorder(gradient, lineWidth: 5).blur(radius: 4)
                shape.strokeBorder(gradient, lineWidth: 1.5)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Pulsing pink glow in the exact shape of the detected subject.
struct SubjectGlow: View {
    let mask: UIImage
    @State private var pulse = false

    var body: some View {
        let base = Image(uiImage: mask).renderingMode(.template).resizable()
        ZStack {
            base.scaledToFit()
                .foregroundStyle(Theme.pink)
                .blur(radius: 22)
                .opacity(pulse ? 0.95 : 0.35)
            base.scaledToFit()
                .foregroundStyle(Theme.pinkSoft)
                .opacity(pulse ? 0.25 : 0.05)
        }
        .compositingGroup()
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

/// Status text with a pink shimmer sweeping across it.
struct ShimmerText: View {
    let text: String

    var body: some View {
        TimelineView(.animation) { timeline in
            let p = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
            Text(text)
                .font(Theme.body(16, weight: .semibold))
                .foregroundStyle(LinearGradient(stops: [
                    .init(color: Theme.ink.opacity(0.35), location: 0),
                    .init(color: Theme.pink, location: p),
                    .init(color: Theme.ink.opacity(0.35), location: min(1, p + 0.25))
                ], startPoint: .leading, endPoint: .trailing))
        }
    }
}
