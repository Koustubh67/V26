import SwiftUI

struct ResultOverlay: View {
    @ObservedObject var vm: MatchViewModel
    let onExit: () -> Void
    var onFindAnother: (() -> Void)?

    @State private var shown = false
    @State private var confetti = 0

    private var outcomeTitle: String {
        guard let result = vm.state?.result else { return "Match over" }
        guard let winner = result.winner else { return "It's a tie!" }
        if vm.isPassAndPlay { return "\(vm.name(winner)) wins!" }
        return winner == vm.localSide ? "You won!" : "You lost"
    }

    private var isWin: Bool {
        guard let winner = vm.state?.result?.winner else { return false }
        return vm.isPassAndPlay || winner == vm.localSide
    }

    private var isTie: Bool { vm.state?.result == .tie }

    private var accent: Color { isWin ? Theme.accent : (isTie ? Theme.gold : Theme.danger) }

    var body: some View {
        ZStack {
            Theme.background.opacity(0.96).ignoresSafeArea()
            AppBackground(glow: accent).opacity(0.9)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    Spacer(minLength: 24)
                    headline
                    if let state = vm.state, state.result != nil {
                        scorecard(state).appear(1)
                    }
                    if !vm.isPassAndPlay {
                        streakRow.appear(2)
                    }
                    buttons.appear(3)
                }
                .padding(20)
            }
            ConfettiBurst(trigger: confetti, count: 120, origin: UnitPoint(x: 0.5, y: 0.2), duration: 3.2)
                .ignoresSafeArea()
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.55).delay(0.1)) { shown = true }
            if isWin {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { confetti += 1 }
            }
        }
    }

    private var headline: some View {
        VStack(spacing: 12) {
            Image(systemName: isWin ? "trophy.fill" : (isTie ? "equal.circle.fill" : "cloud.rain.fill"))
                .font(.system(size: 46, weight: .bold))
                .foregroundColor(isWin ? Theme.ink : accent)
                .frame(width: 104, height: 104)
                .background(Circle().fill(isWin ? AnyShapeStyle(LinearGradient(colors: [Theme.gold, Theme.accent], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(accent.opacity(0.14))))
                .shadow(color: accent.opacity(isWin ? 0.55 : 0), radius: 30)
                .scaleEffect(shown ? 1 : 0.3)
                .rotationEffect(.degrees(shown ? 0 : -30))
            Text(outcomeTitle)
                .font(.display(44, .black))
                .foregroundColor(isWin ? Theme.accent : Theme.textPrimary)
                .multilineTextAlignment(.center)
                .scaleEffect(shown ? 1 : 0.8)
                .opacity(shown ? 1 : 0)
            if let result = vm.state?.result {
                let winnerName = result.winner.map { vm.isPassAndPlay ? vm.name($0) : ($0 == vm.localSide ? "You" : vm.name($0)) } ?? ""
                Text(result.description(winnerName: winnerName))
                    .font(.ui(16, .semibold))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            if let note = vm.endNote {
                Chip(text: note, icon: "info.circle.fill", color: Theme.textSecondary)
            }
        }
    }

    private func scorecard(_ state: MatchState) -> some View {
        VStack(spacing: 0) {
            ForEach(state.innings, id: \.number) { innings in
                let won = innings.batter == state.result?.winner
                HStack(spacing: 12) {
                    OpponentPortrait(vm: vm, side: innings.batter, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(vm.name(innings.batter))
                            .font(.ui(16, .bold))
                            .foregroundColor(Theme.textPrimary)
                            .lineLimit(1)
                        Text(innings.number == 1 ? "Batted first" : "Chased")
                            .font(.ui(12, .semibold))
                            .foregroundColor(Theme.textTertiary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(innings.scoreText)
                            .font(.number(26, .black))
                            .foregroundColor(won ? Theme.accent : Theme.textPrimary)
                        Text("\(MatchState.oversText(innings.legalBalls)) overs")
                            .font(.ui(12, .semibold))
                            .foregroundColor(Theme.textTertiary)
                    }
                }
                .padding(16)
                if innings.number == 1 && state.innings.count > 1 {
                    Rectangle().fill(Theme.stroke).frame(height: 1).padding(.horizontal, 16)
                }
            }
            if state.innings.count == 1 {
                Rectangle().fill(Theme.stroke).frame(height: 1).padding(.horizontal, 16)
                HStack(spacing: 12) {
                    OpponentPortrait(vm: vm, side: state.firstBatter.other, size: 38)
                    Text(vm.name(state.firstBatter.other))
                        .font(.ui(16, .bold))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                    Text("Didn't bat").font(.ui(13, .semibold)).foregroundColor(Theme.textTertiary)
                }
                .padding(16)
            }
        }
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
    }

    private var streakRow: some View {
        let stats = vm.careerStats
        return HStack(spacing: 10) {
            StatTile(label: "Win streak", value: "\(stats.winStreak)", tint: stats.winStreak > 0 ? Theme.gold : Theme.textPrimary, icon: "flame.fill")
            StatTile(label: "Played", value: "\(stats.matchesPlayed)", icon: "sportscourt.fill")
            StatTile(label: "Win rate", value: "\(Int((stats.winRate * 100).rounded()))%", icon: "percent")
        }
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            if !vm.looksOnline {
                Button {
                    Haptics.shared.impact(.medium)
                    vm.rematch()
                } label: {
                    Label("Play again", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(PrimaryButtonStyle(tint: vm.mode.style.color))
                .accessibilityLabel("Rematch")
            } else if let onFindAnother, vm.mode == .quick {
                Button {
                    Haptics.shared.impact(.medium)
                    onFindAnother()
                } label: {
                    Label("Find another match", systemImage: "bolt.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            Button("Back to home", action: onExit)
                .buttonStyle(SecondaryButtonStyle())
        }
        .padding(.top, 4)
    }
}
