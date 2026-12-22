import SwiftUI

/// Full scorecard for a finished match: the result, then every innings over by over.
struct ScorecardSheet: View {
    let match: MatchSummary
    @Environment(\.dismiss) private var dismiss

    private var kind: MatchMode { match.resolvedKind }
    private var tint: Color { kind.style.color }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Scorecard")
                    .font(.display(28, .black))
                    .foregroundColor(Theme.textPrimary)
                Spacer()
                ShareLink(item: shareText) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 38 * 0.38, weight: .bold))
                        .foregroundColor(Theme.textPrimary)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Theme.surfaceRaised.opacity(0.85)))
                        .overlay(Circle().stroke(Theme.strokeStrong, lineWidth: 1))
                }
                .buttonStyle(PressableStyle(scale: 0.9))
                .accessibilityLabel("Share scorecard")
                CircleIconButton(icon: "xmark", accessibility: "Close", size: 38) { dismiss() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 8)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header.appear(0)
                    result.appear(1)
                    if let innings = match.innings, !innings.isEmpty {
                        ForEach(Array(innings.enumerated()), id: \.offset) { index, digest in
                            inningsCard(digest, number: index + 1,
                                        target: index == 1 ? innings[0].runs.map { $0 + 1 } : nil)
                                .appear(index + 2)
                        }
                        legend.appear(innings.count + 2)
                    } else {
                        Text("Ball-by-ball details are saved for matches played from now on.")
                            .font(.ui(14))
                            .foregroundColor(Theme.textSecondary)
                            .cardStyle()
                            .appear(2)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .background(AppBackground(glow: tint))
    }

    // MARK: Sharing

    /// Plain-text scorecard for the share sheet (Messages, WhatsApp, Notes…).
    private var shareText: String {
        var lines = ["Roovix · \(formatLine)", "vs \(match.opponent)", match.detail, ""]
        for (index, digest) in (match.innings ?? []).enumerated() {
            lines.append("\(index == 0 ? "1st" : "2nd") innings · \(digest.batter): \(digest.score)")
            if !digest.balls.isEmpty { lines.append(digest.balls.joined(separator: " · ")) }
            lines.append("")
        }
        lines.append("Played on Roovix, hand cricket on iPhone.")
        return lines.joined(separator: "\n")
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            ModeBadge(mode: kind, size: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text("vs \(match.opponent)")
                    .font(.display(24))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(formatLine)
                    .font(.ui(14, .semibold))
                    .foregroundColor(tint)
                Text(Self.dateFormatter.string(from: match.date))
                    .font(.ui(13))
                    .foregroundColor(Theme.textTertiary)
            }
            Spacer(minLength: 0)
        }
    }

    private var formatLine: String {
        var parts = [kind.style.title]
        if let format = match.format { parts += [format.title, format.subtitle] }
        return parts.joined(separator: " · ")
    }

    private var result: some View {
        let color: Color = {
            if kind == .passAndPlay { return tint }
            switch match.outcome {
            case .won: return Theme.accent
            case .lost: return Theme.danger
            case .tied: return Theme.gold
            }
        }()
        let icon: String = {
            switch match.outcome {
            case .won: return "trophy.fill"
            case .lost: return "flag.fill"
            case .tied: return "equal.circle.fill"
            }
        }()
        return HStack(spacing: 12) {
            Image(systemName: kind == .passAndPlay ? "person.2.fill" : icon)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(color)
                .frame(width: 40, height: 40)
                .background(Circle().fill(color.opacity(0.15)))
            Text(match.detail)
                .font(.ui(16, .bold))
                .foregroundColor(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .cardStyle(padding: 14, tint: color)
        .accessibilityElement(children: .combine)
    }

    // MARK: Innings

    private func inningsCard(_ digest: InningsDigest, number: Int, target: Int?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(number == 1 ? "1st innings" : "2nd innings" + (target.map { " · target \($0)" } ?? ""))
                        .font(.ui(12, .bold))
                        .foregroundColor(Theme.textTertiary)
                        .textCase(.uppercase)
                    Text(digest.batter)
                        .font(.ui(18, .bold))
                        .foregroundColor(digest.isMine ? Theme.textPrimary : Theme.textSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(digest.score)
                        .font(.number(30))
                        .foregroundColor(digest.isMine ? tint : Theme.textPrimary)
                    Text(digest.legalBalls == 1 ? "1 ball" : "\(digest.legalBalls) balls")
                        .font(.ui(12, .semibold))
                        .foregroundColor(Theme.textTertiary)
                }
            }
            if digest.balls.isEmpty {
                Text("Did not bat")
                    .font(.ui(14))
                    .foregroundColor(Theme.textSecondary)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(digest.overs.enumerated()), id: \.offset) { index, over in
                        HStack(alignment: .top, spacing: 10) {
                            Text("Over \(index + 1)")
                                .font(.ui(12, .bold))
                                .foregroundColor(Theme.textTertiary)
                                .frame(width: 52, alignment: .leading)
                                .padding(.top, 9)
                            FlowLayout(spacing: 6) {
                                ForEach(Array(over.enumerated()), id: \.offset) { _, ball in
                                    BallChip(label: ball, size: 34)
                                }
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Over \(index + 1): " + over.map(BallChip.spoken).joined(separator: ", "))
                    }
                }
            }
        }
        .cardStyle(tint: digest.isMine ? tint : nil)
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem("6", "Six+")
            legendItem("4", "Four, five")
            legendItem("W", "Wicket")
            legendItem("•", "Dot")
            legendItem(InningsDigest.wideLabel, "Wide")
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func legendItem(_ label: String, _ title: String) -> some View {
        HStack(spacing: 5) {
            BallChip(label: label, size: 16)
            Text(title)
                .font(.ui(11, .semibold))
                .foregroundColor(Theme.textTertiary)
                .lineLimit(1)
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()
}

/// Lays children out left to right, wrapping onto new lines (an over with wides can be long).
private struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if needed > width, !row.indices.isEmpty {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}
