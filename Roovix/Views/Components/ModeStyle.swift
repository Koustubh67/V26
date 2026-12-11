import SwiftUI

/// Visual identity for each game mode, so every mode looks and feels different everywhere it
/// appears: the Play tab, setup sheets, the match header and match history.
struct ModeStyle {
    let title: String
    let tagline: String
    let icon: String
    let color: Color
    let deep: Color
    let isOnline: Bool

    var gradient: LinearGradient {
        LinearGradient(colors: [color, deep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var availability: String { isOnline ? "Online" : "Offline" }
}

extension MatchMode {
    var style: ModeStyle {
        switch self {
        case .quick:
            return ModeStyle(title: "Quick Match", tagline: "A live player, one over, one wicket",
                             icon: "bolt.fill", color: Theme.accent, deep: Theme.accentDeep, isOnline: true)
        case .friends:
            return ModeStyle(title: "Friends", tagline: "Private room with a 6-digit code",
                             icon: "person.2.fill", color: Theme.violet, deep: Theme.violetDeep, isOnline: true)
        case .solo:
            return ModeStyle(title: "Solo", tagline: "Take on Rookie, Pro or Legend",
                             icon: "figure.cricket", color: Theme.sky, deep: Theme.skyDeep, isOnline: false)
        case .passAndPlay:
            return ModeStyle(title: "Pass & Play", tagline: "Two players, one phone",
                             icon: "iphone", color: Theme.green, deep: Theme.greenDeep, isOnline: false)
        }
    }
}

/// Rounded-square mode icon with the mode's gradient.
struct ModeBadge: View {
    let mode: MatchMode
    var size: CGFloat = 44

    var body: some View {
        let style = mode.style
        Image(systemName: style.icon)
            .font(.system(size: size * 0.44, weight: .bold))
            .foregroundColor(Theme.ink)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                    .fill(style.gradient)
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                            .fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center))
                    )
            )
            .shadow(color: style.color.opacity(0.35), radius: size * 0.2, y: size * 0.08)
    }
}

/// Solo opponent portrait: difficulty icon on a sky disc.
struct OpponentBadge: View {
    let difficulty: AIDifficulty
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: difficulty.icon)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundColor(Theme.ink)
            .frame(width: size, height: size)
            .background(Circle().fill(MatchMode.solo.style.gradient))
            .overlay(Circle().fill(LinearGradient(colors: [.white.opacity(0.3), .clear], startPoint: .top, endPoint: .center)))
    }
}

/// Three-pip difficulty meter.
struct DifficultyMeter: View {
    let level: Int
    var color: Color = Theme.sky

    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...3, id: \.self) { index in
                Capsule()
                    .fill(index <= level ? color : Theme.strokeStrong)
                    .frame(width: 14, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}
