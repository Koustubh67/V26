import SwiftUI

/// One finished match in history. The mode badge and colour make each kind of match easy to tell
/// apart, and each innings shows ball by ball (6 · 4 · 1 · W). Tapping opens the full scorecard.
struct MatchRow: View {
    let match: MatchSummary

    /// Balls that fit on one line of the row; longer innings end in "+N".
    static let ballsPerLine = 7

    private var kind: MatchMode { match.resolvedKind }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ModeBadge(mode: kind, size: 46)
                VStack(alignment: .leading, spacing: 4) {
                    Text("vs \(match.opponent)")
                        .font(.ui(16, .bold))
                        .foregroundColor(Theme.textPrimary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.ui(13))
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 6) {
                    outcomeChip
                    if match.innings == nil {
                        // Older matches only saved the final scores.
                        Text("\(match.myScore)  ·  \(match.opponentScore)")
                            .font(.number(13, .bold))
                            .foregroundColor(Theme.textSecondary)
                    }
                }
            }
            if let innings = match.innings, !innings.isEmpty {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(innings.enumerated()), id: \.offset) { _, digest in
                            line(digest)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Theme.textTertiary)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceSunken.opacity(0.7)))
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.surface))
        .overlay(alignment: .topLeading) {
            // Mode-coloured edge, so each row's mode reads at a glance.
            Capsule().fill(kind.style.color).frame(width: 3, height: 28).padding(.leading, 1).padding(.top, 23)
        }
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private func line(_ digest: InningsDigest) -> some View {
        let shown = digest.balls.count > Self.ballsPerLine
            ? Array(digest.balls.prefix(Self.ballsPerLine - 1)) : digest.balls
        let hidden = digest.balls.count - shown.count
        return HStack(spacing: 8) {
            Text(digest.batter)
                .font(.ui(13, digest.isMine ? .bold : .semibold))
                .foregroundColor(digest.isMine ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
                .frame(width: 56, alignment: .leading)
            Text(digest.score)
                .font(.number(14, .bold))
                .foregroundColor(digest.isMine ? kind.style.color : Theme.textPrimary)
                .frame(width: 40, alignment: .leading)
            HStack(spacing: 4) {
                ForEach(Array(shown.enumerated()), id: \.offset) { _, ball in
                    BallChip(label: ball, size: 21)
                }
                if hidden > 0 {
                    Text("+\(hidden)")
                        .font(.number(11, .bold))
                        .foregroundColor(Theme.textTertiary)
                        .padding(.leading, 2)
                }
                if digest.balls.isEmpty {
                    Text("Did not bat")
                        .font(.ui(12, .semibold))
                        .foregroundColor(Theme.textTertiary)
                }
            }
        }
    }

    private var subtitle: String {
        if kind == .passAndPlay { return match.detail }
        var parts = [kind.style.title]
        if let format = match.format { parts.append(format.title) }
        parts.append(Self.relative(match.date))
        return parts.joined(separator: " · ")
    }

    private var accessibilitySummary: String {
        var parts = ["vs \(match.opponent)", subtitle]
        if kind != .passAndPlay { parts.append(match.outcome.rawValue.capitalized) }
        if let innings = match.innings {
            for digest in innings {
                let balls = digest.balls.map(BallChip.spoken).joined(separator: ", ")
                parts.append("\(digest.batter) \(digest.score)" + (balls.isEmpty ? "" : ": \(balls)"))
            }
        } else {
            parts.append("\(match.myScore) to \(match.opponentScore)")
        }
        return parts.joined(separator: ". ")
    }

    @ViewBuilder
    private var outcomeChip: some View {
        if kind == .passAndPlay {
            Chip(text: "2 players", color: kind.style.color)
        } else {
            switch match.outcome {
            case .won: Chip(text: "Won", color: Theme.accent, filled: true)
            case .lost: Chip(text: "Lost", color: Theme.danger)
            case .tied: Chip(text: "Tied", color: Theme.gold)
            }
        }
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("dMMM")
        return formatter
    }()

    /// Compact "5m ago" style so the row never truncates.
    static func relative(_ date: Date) -> String {
        let seconds = Date().timeIntervalSince(date)
        switch seconds {
        case ..<60: return "just now"
        case ..<3600: return "\(Int(seconds / 60))m ago"
        case ..<86_400: return "\(Int(seconds / 3600))h ago"
        case ..<(7 * 86_400): return "\(Int(seconds / 86_400))d ago"
        default: return dayFormatter.string(from: date)
        }
    }
}
