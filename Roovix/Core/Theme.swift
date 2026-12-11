import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Design tokens: a deep navy-indigo canvas, a bright yellow brand colour, purple and green
/// accents, and a distinct colour for each game mode.
enum Theme {
    // Canvas
    static let background = Color(hex: 0x0A0C1B)      // deepest navy
    static let backgroundTop = Color(hex: 0x141432)   // top of the background gradient
    static let surface = Color(hex: 0x191838)         // cards, bars
    static let surfaceRaised = Color(hex: 0x2B2951)   // elevated surfaces
    static let surfaceSunken = Color(hex: 0x070814)   // wells, below the background
    static let stroke = Color(hex: 0x27254A)          // borders
    static let strokeStrong = Color(hex: 0x463E7A)    // control borders, inactive dots

    // Text
    static let textPrimary = Color(hex: 0xFFFFFF)
    static let textSecondary = Color(hex: 0xA9A7D4)
    static let textTertiary = Color(hex: 0x8583B5)    // 4.8:1 on cards

    // Brand + semantic
    static let accent = Color(hex: 0xFFC81A)          // brand yellow
    static let accentDeep = Color(hex: 0xF2A90F)
    static let ink = Color(hex: 0x0A0C1B)             // text/icons on bright fills
    static let success = Color(hex: 0x66DD2A)
    static let danger = Color(hex: 0xFF3D6E)          // wickets, losses, errors
    static let dangerDeep = Color(hex: 0xC80F48)
    static let gold = Color(hex: 0xFF9F1C)            // orange: ties, power moves, sixes, best score
    static let cream = Color(hex: 0xF5EEDC)           // second player's hand

    // Mode identities
    static let sky = Color(hex: 0x56CBFF)
    static let skyDeep = Color(hex: 0x2F6BFF)
    static let violet = Color(hex: 0xA47EF5)          // purple
    static let violetDeep = Color(hex: 0x7A45E8)
    static let green = Color(hex: 0x66DD2A)
    static let greenDeep = Color(hex: 0x2FA80E)

    static let cardRadius: CGFloat = 24
    static let controlRadius: CGFloat = 18
}

extension Font {
    /// Big, friendly headline face.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// Everyday interface text.
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// Scores and counters: rounded with fixed-width digits so they don't jitter while animating.
    static func number(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

// MARK: - Backgrounds

/// Dark gradient with two soft "floodlight" glows. `glow` tints the left light per screen
/// (purple by default); the right one is a faint blue.
struct AppBackground: View {
    var glow: Color = Theme.violetDeep

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.backgroundTop, Theme.background, Theme.background],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [glow.opacity(0.17), .clear],
                           center: UnitPoint(x: 0.05, y: -0.04), startRadius: 0, endRadius: 400)
            RadialGradient(colors: [Theme.sky.opacity(0.07), .clear],
                           center: UnitPoint(x: 1.05, y: 0.02), startRadius: 0, endRadius: 360)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.accent
    var foreground: Color = Theme.ink
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration, tint: tint, foreground: foreground, height: height)
    }

    private struct StyledButton: View {
        let configuration: Configuration
        let tint: Color
        let foreground: Color
        let height: CGFloat
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
            configuration.label
                .font(.ui(17, .bold))
                .foregroundColor(foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(
                    shape.fill(tint)
                        .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.22), .clear],
                                                           startPoint: .top, endPoint: .center)))
                )
                .shadow(color: tint.opacity(isEnabled ? 0.32 : 0), radius: 14, y: 6)
                .opacity(isEnabled ? 1 : 0.4)
                .scaleEffect(configuration.isPressed ? 0.96 : 1)
                .brightness(configuration.isPressed ? -0.05 : 0)
                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
        }
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.textPrimary
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
        return configuration.label
            .font(.ui(17, .bold))
            .foregroundColor(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(shape.fill(Theme.surfaceRaised.opacity(configuration.isPressed ? 1 : 0.75)))
            .overlay(shape.stroke(Theme.strokeStrong, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Springy press feedback for whole cards and tiles.
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .brightness(configuration.isPressed ? 0.03 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

/// Round icon button used in headers (info, close, sound).
struct CircleIconButton: View {
    let icon: String
    let accessibility: String
    var size: CGFloat = 42
    var tint: Color = Theme.textPrimary
    let action: () -> Void

    var body: some View {
        Button(action: {
            Haptics.shared.tap()
            action()
        }) {
            Image(systemName: icon)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundColor(tint)
                .frame(width: size, height: size)
                .background(Circle().fill(Theme.surfaceRaised.opacity(0.85)))
                .overlay(Circle().stroke(Theme.strokeStrong, lineWidth: 1))
        }
        .buttonStyle(PressableStyle(scale: 0.9))
        .accessibilityLabel(accessibility)
    }
}

// MARK: - Surfaces

extension View {
    /// Standard card: raised surface, hairline stroke, continuous corners.
    func cardStyle(padding: CGFloat = 18, radius: CGFloat = Theme.cardRadius, tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                shape.fill(Theme.surface)
                    .overlay(
                        shape.fill(LinearGradient(colors: [(tint ?? .white).opacity(tint == nil ? 0.03 : 0.16), .clear],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
            )
            .overlay(shape.stroke(tint?.opacity(0.22) ?? Theme.stroke, lineWidth: 1))
    }
}

struct SectionTitle: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.display(20, .bold))
                .foregroundColor(Theme.textPrimary)
            Spacer()
            if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: 3) {
                        Text(actionTitle)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .font(.ui(14, .semibold))
                    .foregroundColor(Theme.accent)
                }
            }
        }
    }
}

/// Small capsule label, e.g. "Online", "Won".
struct Chip: View {
    let text: String
    var icon: String?
    var color: Color = Theme.textSecondary
    var filled = false

    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 10, weight: .bold)) }
            Text(text)
        }
        .font(.ui(12, .bold))
        .foregroundColor(filled ? Theme.ink : color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(filled ? color : color.opacity(0.14)))
        .fixedSize()
    }
}

struct StatTile: View {
    let label: String
    let value: String
    var tint: Color = Theme.textPrimary
    var icon: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundColor(tint.opacity(0.9))
                }
                Text(label)
                    .font(.ui(13, .semibold))
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Text(value)
                .font(.number(26))
                .foregroundColor(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
    }
}

/// Pulsing status dot ("live", "online").
struct LiveDot: View {
    var color: Color = Theme.accent
    var size: CGFloat = 8
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle().fill(color.opacity(0.5))
                .frame(width: size, height: size)
                .scaleEffect(pulse ? 2.4 : 1)
                .opacity(pulse ? 0 : 0.8)
            Circle().fill(color).frame(width: size, height: size)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}

// MARK: - Motion

private struct AppearModifier: ViewModifier {
    let delay: Double
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 22)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(response: 0.6, dampingFraction: 0.82).delay(delay)) { shown = true }
            }
    }
}

extension View {
    /// Staggered entrance: fades and floats in, `index` steps after the first element.
    func appear(_ index: Int, step: Double = 0.07) -> some View {
        modifier(AppearModifier(delay: 0.05 + Double(index) * step))
    }

    /// iOS 17+ bounce on SF Symbols when `value` changes; no-op before that.
    @ViewBuilder
    func symbolBounce<V: Equatable>(value: V) -> some View {
        if #available(iOS 17.0, *) {
            self.symbolEffect(.bounce, value: value)
        } else {
            self
        }
    }

    /// Sheet chrome that matches the app (iOS 16.4+ for the custom background and radius).
    @ViewBuilder
    func themedSheet() -> some View {
        if #available(iOS 16.4, *) {
            self.presentationBackground(Theme.background)
                .presentationCornerRadius(32)
                .presentationDragIndicator(.visible)
        } else {
            self.presentationDragIndicator(.visible)
        }
    }
}

/// Horizontal shake, e.g. for a wicket. Animate `animatableData` from 0 to 1.
struct ShakeEffect: GeometryEffect {
    var travel: CGFloat = 10
    var shakes: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let x = travel * sin(animatableData * .pi * shakes * 2) * (1 - animatableData)
        return ProjectionTransform(CGAffineTransform(translationX: x, y: 0))
    }
}
