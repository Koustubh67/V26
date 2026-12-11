import SwiftUI

/// One delivery drawn as a coloured ball, the same everywhere it appears (live strip, history,
/// scorecard): gold for 6 and up, lime for 4–5, red for a wicket, muted for dots and wides.
struct BallChip: View {
    let label: String
    var size: CGFloat = 32

    var body: some View {
        let tone = Tone(label: label)
        Text(label)
            .font(.number(size * (label.count > 1 ? 0.36 : 0.42), .heavy))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundColor(tone.foreground)
            .frame(width: size, height: size)
            .background(Circle().fill(tone.background))
            .overlay(Circle().stroke(tone.stroke, lineWidth: 1))
            .accessibilityLabel(Self.spoken(label))
    }

    struct Tone {
        let foreground: Color
        let background: Color
        let stroke: Color

        init(label: String) {
            let runs = Int(label) ?? 0
            if label == "W" {
                foreground = .white
                background = Theme.danger
                stroke = .clear
            } else if runs >= 6 {
                foreground = Theme.ink
                background = Theme.gold
                stroke = .clear
            } else if runs >= 4 {
                foreground = Theme.ink
                background = Theme.accent
                stroke = .clear
            } else if runs == 0 {
                // Dot ball ("•") or wide ("wd").
                foreground = Theme.textTertiary
                background = Theme.surfaceSunken
                stroke = Theme.strokeStrong
            } else {
                foreground = Theme.textPrimary
                background = Theme.surfaceRaised
                stroke = .clear
            }
        }
    }

    /// How VoiceOver reads a ball: "6", "wicket", "dot ball", "wide".
    static func spoken(_ label: String) -> String {
        switch label {
        case "W": return "wicket"
        case "•": return "dot ball"
        case InningsDigest.wideLabel: return "wide"
        default: return label
        }
    }
}
