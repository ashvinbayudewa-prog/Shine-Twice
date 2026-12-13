import SwiftUI

/// Minimal, clean look: white canvas, one bold rounded title, pink accents, pill-shaped controls.
enum Theme {
    static let pink = Color(red: 1.0, green: 0.18, blue: 0.48)
    static let pinkSoft = Color(red: 1.0, green: 0.45, blue: 0.72)
    static let peach = Color(red: 1.0, green: 0.62, blue: 0.56)
    static let lavender = Color(red: 0.80, green: 0.47, blue: 1.0)
    static let ink = Color(red: 0.07, green: 0.07, blue: 0.08)
    static let pill = Color(red: 0.94, green: 0.94, blue: 0.95)

    /// Colors for the animated glow. First and last match so the rotation loops seamlessly.
    static let glowColors: [Color] = [pink, pinkSoft, lavender, peach, pink]

    static func title(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .rounded)
    }

    static func body(_ size: CGFloat = 16, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// The Shine Twice logo: a pink disc with a doubled "S" and a sparkle.
struct LogoMark: View {
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [Theme.pink, Theme.pinkSoft],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Text("S")
                .font(.system(size: size * 0.62, weight: .black, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.35))
                .offset(x: size * 0.06, y: size * 0.05)
            Text("S")
                .font(.system(size: size * 0.62, weight: .black, design: .rounded))
                .foregroundStyle(Color.white)
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.2, weight: .bold))
                .foregroundStyle(Color.white)
                .offset(x: size * 0.25, y: -size * 0.25)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Shine Twice")
    }
}

/// Title bar shown at the top of every screen after the home page.
struct TopBar<Trailing: View>: View {
    let trailing: Trailing

    init(@ViewBuilder trailing: () -> Trailing) {
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 10) {
            LogoMark(size: 34)
            Text("Shine Twice")
                .font(Theme.title(24))
                .foregroundStyle(Theme.ink)
            Spacer()
            trailing
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}

struct PillButtonStyle: ButtonStyle {
    var filled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.body(16, weight: .semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .foregroundStyle(filled ? Color.white : Theme.ink)
            .background(Capsule().fill(filled ? Theme.pink : Theme.pill))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25), value: configuration.isPressed)
    }
}
