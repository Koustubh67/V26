import SwiftUI

/// Matches tab: your record and every match you've played, filterable by mode.
struct MatchesView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var vm = MatchesViewModel()
    @Namespace private var filterPill

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Matches")
                        .font(.display(34, .black))
                        .foregroundColor(Theme.textPrimary)
                    Text("Every game you've played on this phone.")
                        .font(.ui(15))
                        .foregroundColor(Theme.textSecondary)
                }
                .appear(0)

                if vm.isEmpty {
                    emptyState.appear(1)
                } else {
                    recordCard.appear(1)
                    filterBar.appear(2)
                    list.appear(3)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, MainTabView.tabBarClearance)
        }
        .background(AppBackground(glow: vm.filter?.style.color ?? Theme.accent))
        .animation(.easeInOut(duration: 0.35), value: vm.filter)
        .sheet(item: $vm.selectedMatch) { match in
            ScorecardSheet(match: match).themedSheet()
        }
    }

    // MARK: Record

    private var recordCard: some View {
        let summary = vm.summary
        let tint = vm.filter?.style.color ?? Theme.accent
        return HStack(spacing: 20) {
            WinRing(won: summary.won, lost: summary.lost, tied: summary.tied, tint: tint)
                .frame(width: 104, height: 104)
            VStack(alignment: .leading, spacing: 12) {
                Text(vm.filter == .passAndPlay ? "Local games" : "Your record")
                    .font(.ui(14, .semibold))
                    .foregroundColor(Theme.textSecondary)
                if vm.filter == .passAndPlay {
                    Text("Pass & Play games are between two people on this phone, so they don't count toward your record.")
                        .font(.ui(13))
                        .foregroundColor(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(spacing: 16) {
                        legend("Won", summary.won, Theme.accent)
                        legend("Lost", summary.lost, Theme.danger)
                        legend("Tied", summary.tied, Theme.gold)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .cardStyle(tint: vm.filter?.style.color)
    }

    private func legend(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(.number(24))
                .foregroundColor(Theme.textPrimary)
                .contentTransition(.numericText())
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.ui(12, .semibold)).foregroundColor(Theme.textTertiary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Filters

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(vm.filters, id: \.self) { mode in
                    filterChip(mode)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -20)
    }

    private func filterChip(_ mode: MatchMode?) -> some View {
        let selected = vm.filter == mode
        let color = mode?.style.color ?? Theme.accent
        let title = mode?.style.title ?? "All"
        return Button {
            Haptics.shared.selection()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { vm.filter = mode }
        } label: {
            HStack(spacing: 6) {
                if let mode {
                    Image(systemName: mode.style.icon).font(.system(size: 12, weight: .bold))
                }
                Text(title)
                Text("\(vm.count(for: mode))")
                    .font(.number(12, .bold))
                    .opacity(0.7)
            }
            .font(.ui(14, .bold))
            .foregroundColor(selected ? Theme.ink : Theme.textSecondary)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background {
                if selected {
                    Capsule().fill(color).matchedGeometryEffect(id: "filter", in: filterPill)
                } else {
                    Capsule().fill(Theme.surface)
                }
            }
            .overlay(Capsule().stroke(selected ? .clear : Theme.stroke, lineWidth: 1))
        }
        .buttonStyle(PressableStyle(scale: 0.94))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: List

    @ViewBuilder
    private var list: some View {
        let sections = vm.sections
        if sections.isEmpty, let mode = vm.filter {
            VStack(spacing: 12) {
                ModeBadge(mode: mode, size: 56)
                Text("No \(mode.style.title) matches yet")
                    .font(.display(18, .bold))
                    .foregroundColor(Theme.textPrimary)
                Text(mode.style.tagline + ".")
                    .font(.ui(14))
                    .foregroundColor(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 30)
        } else {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(sections) { section in
                    Text(section.title)
                        .font(.ui(14, .bold))
                        .foregroundColor(Theme.textTertiary)
                        .padding(.top, 8)
                    ForEach(section.matches) { match in
                        Button {
                            Haptics.shared.selection()
                            vm.selectedMatch = match
                        } label: {
                            MatchRow(match: match)
                        }
                        .buttonStyle(PressableStyle(scale: 0.98))
                        .accessibilityIdentifier("matchRow")
                        .accessibilityHint("Opens the full scorecard")
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
            }
        }
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(spacing: 18) {
            HStack(spacing: -8) {
                HandGlyph(number: 3, tint: Theme.accent, size: 66).rotationEffect(.degrees(-10))
                HandGlyph(number: 5, tint: Theme.cream, size: 66).scaleEffect(x: -1, y: 1).rotationEffect(.degrees(10))
            }
            .padding(.top, 10)
            Text("No matches yet")
                .font(.display(24))
                .foregroundColor(Theme.textPrimary)
            Text("Play your first match and it'll show up here, with your record for each mode.")
                .font(.ui(15))
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
            Button {
                Haptics.shared.tap()
                appState.tab = .play
            } label: {
                Label("Play a match", systemImage: "play.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, 4)
        }
        .padding(.vertical, 26)
        .cardStyle(padding: 22)
    }
}

/// Donut showing the share of wins, losses and ties, with the win rate in the middle.
private struct WinRing: View {
    let won: Int
    let lost: Int
    let tied: Int
    let tint: Color
    @State private var progress: CGFloat = 0

    private var total: Int { won + lost + tied }

    var body: some View {
        let t = CGFloat(max(1, total))
        let wonEnd = CGFloat(won) / t
        let lostEnd = wonEnd + CGFloat(lost) / t
        ZStack {
            Circle().stroke(Theme.surfaceRaised, lineWidth: 12)
            if total > 0 {
                segment(from: 0, to: wonEnd, color: Theme.accent)
                segment(from: wonEnd, to: lostEnd, color: Theme.danger)
                segment(from: lostEnd, to: 1, color: Theme.gold)
            }
            VStack(spacing: 0) {
                Text(total == 0 ? "–" : "\(Int((Double(won) / Double(total) * 100).rounded()))%")
                    .font(.number(24))
                    .foregroundColor(Theme.textPrimary)
                    .contentTransition(.numericText())
                Text("win rate")
                    .font(.ui(11, .semibold))
                    .foregroundColor(Theme.textTertiary)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 1.1, dampingFraction: 0.85).delay(0.15)) { progress = 1 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(won) won, \(lost) lost, \(tied) tied")
    }

    private func segment(from: CGFloat, to: CGFloat, color: Color) -> some View {
        Circle()
            .trim(from: from * progress, to: max(from, to - 0.012) * progress)
            .stroke(color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .opacity(to - from > 0.001 ? 1 : 0)
    }
}
