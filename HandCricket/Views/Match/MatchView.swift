import SwiftUI

struct MatchView: View {
    @StateObject private var vm: MatchViewModel
    let onExit: () -> Void
    var onFindAnother: (() -> Void)?

    @State private var confirmQuit = false
    @State private var showReactions = false

    init(setup: MatchSetup, onExit: @escaping () -> Void, onFindAnother: (() -> Void)? = nil) {
        _vm = StateObject(wrappedValue: MatchViewModel(setup: setup))
        self.onExit = onExit
        self.onFindAnother = onFindAnother
    }

    private var tint: Color { vm.mode.style.color }

    var body: some View {
        ZStack {
            AppBackground(glow: tint)

            VStack(spacing: 12) {
                topBar
                switch vm.phase {
                case .connecting:
                    Spacer()
                    ConnectingPanel(title: "Entering the match", subtitle: "Syncing with \(vm.opponentName)…", tint: tint)
                    Spacer()
                case .toss:
                    TossView(vm: vm)
                default:
                    arena
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            if showReactions && vm.canReact {
                ReactionTray(coolingDown: vm.reactionsCoolingDown) { reaction in
                    vm.send(reaction)
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { showReactions = false }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 58)
                .padding(.horizontal, 16)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(4)
            }

            overlays

            ReactionLayer(bubbles: vm.bubbles, localSide: vm.localSide, opponentName: vm.opponentName)
                .allowsHitTesting(false)
                .zIndex(5)
        }
        .onChange(of: vm.canReact) { canReact in
            if !canReact { showReactions = false }
        }
        .onAppear { vm.onAppear() }
        .onDisappear { vm.teardown() }
        .confirmationDialog(
            vm.looksOnline ? "Leave and forfeit this match?" : "Leave this match?",
            isPresented: $confirmQuit, titleVisibility: .visible
        ) {
            Button(vm.looksOnline ? "Forfeit & Leave" : "Leave Match", role: .destructive) {
                vm.quit()
                onExit()
            }
            Button("Keep Playing", role: .cancel) {}
        } message: {
            Text(vm.looksOnline ? "Leaving counts as a loss." : "Progress in this match will be lost.")
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 12) {
            CircleIconButton(icon: "xmark", accessibility: "Leave match", size: 40) {
                if vm.phase == .finished { onExit() } else { confirmQuit = true }
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                OpponentPortrait(vm: vm, side: vm.localSide.other, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(vm.headerTitle)
                        .font(.ui(16, .bold))
                        .foregroundColor(Theme.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        if vm.looksOnline {
                            LiveDot(color: Theme.danger, size: 6)
                                .accessibilityLabel("Live")
                        }
                        Text(vm.headerSubtitle)
                            .font(.ui(12, .semibold))
                            .foregroundColor(tint)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
            }
            Spacer(minLength: 0)
            if vm.looksOnline {
                CircleIconButton(icon: showReactions ? "face.smiling.fill" : "face.smiling", accessibility: "Reactions", size: 40,
                                 tint: tint) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { showReactions.toggle() }
                }
                .disabled(!vm.canReact)
                .opacity(vm.canReact ? 1 : 0.4)
            }
            SoundToggle(isOn: $vm.soundEnabled)
        }
        .padding(.top, 6)
    }

    // MARK: Arena

    @ViewBuilder
    private var arena: some View {
        if let state = vm.state {
            Scoreboard(vm: vm, state: state, tint: tint)
            PatternStrip(vm: vm, state: state)
            HandsArena(vm: vm, state: state)
                .frame(maxHeight: .infinity)
            OverStrip(innings: vm.displayedInnings ?? state.current)
            ControlDeck(vm: vm, state: state)
        } else {
            Spacer()
        }
    }

    // MARK: Overlays

    @ViewBuilder
    private var overlays: some View {
        if let side = vm.shieldFor {
            PassDeviceShield(name: vm.name(side), tint: side == .p1 ? Theme.accent : Theme.cream) { vm.dismissShield() }
                .transition(.opacity)
                .zIndex(3)
        }
        if vm.phase == .intro, let state = vm.state {
            let batter = vm.label(state.firstBatter)
            BannerOverlay(
                kicker: "1st innings",
                title: batter == "You" ? "You bat first" : "\(batter) bats first",
                lines: ["\(state.format.totalBalls) balls · \(state.format.wickets) wicket\(state.format.wickets == 1 ? "" : "s")"],
                tint: tint
            )
            .transition(.opacity)
            .zIndex(2)
        }
        if vm.phase == .inningsBreak, let state = vm.state, let target = state.target {
            let first = state.innings[0]
            let chaser = vm.label(state.current.batter)
            BannerOverlay(
                kicker: "Innings break",
                title: "Target \(target)",
                lines: [
                    "\(vm.label(first.batter)) scored \(first.scoreText) in \(MatchState.oversText(first.legalBalls)) overs",
                    "\(chaser) need\(chaser == "You" ? "" : "s") \(target) from \(state.format.totalBalls) balls",
                ],
                tint: tint
            )
            .transition(.opacity)
            .zIndex(2)
        }
        if vm.phase == .finished {
            ResultOverlay(vm: vm, onExit: onExit, onFindAnother: onFindAnother)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(4)
        }
    }
}

/// Avatar for a side: player avatar, Solo opponent badge, or a hand for Pass & Play players.
struct OpponentPortrait: View {
    @ObservedObject var vm: MatchViewModel
    let side: PlayerSide
    var size: CGFloat = 34

    var body: some View {
        if let avatar = vm.avatar(side) {
            AvatarView(avatarId: avatar, size: size)
        } else if let difficulty = vm.difficulty, side != vm.localSide {
            OpponentBadge(difficulty: difficulty, size: size)
        } else {
            HandGlyph(number: nil, tint: side == .p1 ? Theme.accent : Theme.cream, size: size * 0.62, outlineColor: Theme.surfaceRaised)
                .frame(width: size, height: size)
                .background(Circle().fill(Theme.surfaceRaised))
        }
    }
}

// MARK: - Scoreboard

private struct Scoreboard: View {
    @ObservedObject var vm: MatchViewModel
    let state: MatchState
    let tint: Color

    @State private var bump = false

    private var inn: InningsState { vm.displayedInnings ?? state.current }
    private var isCompletedInnings: Bool { inn.number < state.inningsNumber }
    private var isChase: Bool { inn.number == 2 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(battingLine)
                        .font(.ui(13, .bold))
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(1)
                    Text(inn.scoreText)
                        .font(.number(50, .black))
                        .foregroundColor(Theme.textPrimary)
                        .contentTransition(.numericText())
                        .scaleEffect(bump ? 1.1 : 1, anchor: .leading)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("\(MatchState.oversText(inn.legalBalls)) of \(state.format.overs) over\(state.format.overs == 1 ? "" : "s")")
                        .font(.ui(13, .semibold))
                        .foregroundColor(Theme.textTertiary)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 6) {
                    Chip(text: inn.number == 1 ? "1st innings" : "2nd innings", color: tint)
                    if isChase, let target = state.target {
                        Text("Target \(target)")
                            .font(.number(22, .heavy))
                            .foregroundColor(Theme.textPrimary)
                    }
                    Text(situationLine)
                        .font(.ui(13, .bold))
                        .foregroundColor(isChase ? tint : Theme.textSecondary)
                        .multilineTextAlignment(.trailing)
                }
            }
            if isChase, let target = state.target {
                ChaseBar(progress: min(1, Double(inn.runs) / Double(max(1, target))), tint: tint)
            }
        }
        .cardStyle(padding: 16, tint: tint)
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: inn.runs)
        .onChange(of: inn.runs) { _ in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.5)) { bump = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { bump = false }
            }
        }
    }

    private var battingLine: String {
        let batter = vm.label(inn.batter)
        return batter == "You" ? "You're batting" : "\(batter) batting"
    }

    private var situationLine: String {
        if isCompletedInnings { return "Innings over" }
        if let need = state.runsNeeded {
            return "Need \(need) from \(state.ballsRemaining)"
        }
        return "\(state.ballsRemaining) ball\(state.ballsRemaining == 1 ? "" : "s") left"
    }
}

private struct ChaseBar: View {
    let progress: Double
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.surfaceSunken)
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.7), tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(8, geo.size.width * progress))
                    .shadow(color: tint.opacity(0.5), radius: 6)
            }
        }
        .frame(height: 8)
        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
        .accessibilityHidden(true)
    }
}

// MARK: - Mind-game strip

private struct PatternStrip: View {
    @ObservedObject var vm: MatchViewModel
    let state: MatchState

    var body: some View {
        let rival = vm.padSide.other
        let moves = state.recentMoves(of: rival)
        HStack(spacing: 8) {
            Image(systemName: "eye.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Theme.violet)
            Text("\(vm.label(rival))'s last 3")
                .font(.ui(13, .semibold))
                .foregroundColor(Theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if moves.isEmpty {
                Text("Nothing to read yet")
                    .font(.ui(13))
                    .foregroundColor(Theme.textTertiary)
            } else {
                ForEach(Array(moves.enumerated()), id: \.offset) { index, number in
                    if index > 0 {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(Theme.textTertiary)
                    }
                    let latest = index == moves.count - 1
                    Text("\(number)")
                        .font(.number(14, .heavy))
                        .foregroundColor(latest ? Theme.ink : Theme.textPrimary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(latest ? Theme.violet : Theme.surfaceRaised))
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: moves)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Hands arena

private struct HandsArena: View {
    @ObservedObject var vm: MatchViewModel
    let state: MatchState

    @State private var confetti = 0
    @State private var shake: CGFloat = 0
    @State private var flash = false

    private var leftSide: PlayerSide { vm.isPassAndPlay ? .p1 : vm.localSide }
    private var revealing: Bool { [.reveal, .inningsBreak, .finished].contains(vm.phase) }

    var body: some View {
        GeometryReader { geo in
            let handSize = min(geo.size.width * 0.3, geo.size.height * 0.48, 132)
            ZStack {
                HStack(spacing: 10) {
                    panel(for: leftSide, handSize: handSize, tint: Theme.accent)
                    panel(for: leftSide.other, handSize: handSize, tint: Theme.cream)
                }
                .modifier(ShakeEffect(travel: 12, animatableData: shake))

                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Theme.danger.opacity(flash ? 0.28 : 0))
                    .allowsHitTesting(false)

                if revealing, let ball = vm.lastBall {
                    ResultBanner(ball: ball)
                        .id(vm.revealCount)
                        .transition(.asymmetric(insertion: .scale(scale: 0.3).combined(with: .opacity),
                                                removal: .opacity))
                } else if let notice = vm.notice {
                    Text(notice)
                        .font(.ui(13, .bold))
                        .foregroundColor(Theme.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Theme.surfaceRaised))
                        .overlay(Capsule().stroke(Theme.strokeStrong, lineWidth: 1))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 12)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            // Overlay, not a ZStack child: the burst is bigger than the arena and must not affect layout.
            .overlay {
                ConfettiBurst(trigger: confetti, origin: UnitPoint(x: 0.5, y: 0.4))
                    .frame(width: geo.size.width + 40, height: geo.size.height + 260)
                    .offset(y: -30)
            }
            .animation(.spring(response: 0.42, dampingFraction: 0.62), value: vm.revealCount)
        }
        .frame(minHeight: 170)
        .onChange(of: vm.revealCount) { _ in celebrate() }
    }

    private func celebrate() {
        guard let ball = vm.lastBall else { return }
        if ball.event == .wicket {
            shake = 0
            withAnimation(.linear(duration: 0.5).delay(0.35)) { shake = 1 }
            withAnimation(.easeOut(duration: 0.15).delay(0.35)) { flash = true }
            withAnimation(.easeIn(duration: 0.5).delay(0.55)) { flash = false }
        } else if ball.runs >= 6 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { confetti += 1 }
        }
    }

    private func panel(for side: PlayerSide, handSize: CGFloat, tint: Color) -> some View {
        let ball = revealing ? vm.lastBall : nil
        // While revealing, roles come from the ball itself (it may have ended the innings).
        let role: Role = ball.map { $0.batter == side ? .bat : .bowl } ?? state.role(of: side)
        let shownNumber: Int? = ball.map { $0.batter == side ? $0.batterMove.number : $0.bowlerMove.number }
        let usedPower = ball.map { $0.batter == side ? $0.powerShot : $0.yorker } ?? false
        let locked: Bool = {
            if vm.isPassAndPlay { return false }
            return side == vm.localSide ? vm.phase == .waiting : vm.opponentLocked
        }()
        let isMine = side == leftSide

        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                OpponentPortrait(vm: vm, side: side, size: 26)
                Text(vm.label(side))
                    .font(.ui(14, .bold))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            HStack(spacing: 4) {
                Image(systemName: role == .bat ? "figure.cricket" : "cricket.ball.fill")
                    .font(.system(size: 10, weight: .bold))
                Text(role == .bat ? "Batting" : "Bowling")
            }
            .font(.ui(11, .heavy))
            .foregroundColor(role == .bat ? Theme.accent : Theme.green)
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
            ZStack(alignment: .topTrailing) {
                PumpingHand(
                    number: shownNumber,
                    tint: tint,
                    size: handSize,
                    pumping: !revealing && (vm.phase == .picking || vm.phase == .waiting)
                )
                .scaleEffect(x: isMine ? 1 : -1, y: 1)
                if let shownNumber, shownNumber > 0 {
                    Text("\(shownNumber)")
                        .font(.number(20, .black))
                        .foregroundColor(Theme.ink)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(tint))
                        .overlay(Circle().stroke(Theme.surface, lineWidth: 3))
                        .offset(x: 10, y: -8)
                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                }
            }
            Spacer(minLength: 0)
            Group {
                if usedPower {
                    Chip(text: role == .bat ? "2x Power" : "Yorker", icon: role == .bat ? "bolt.fill" : "scope", color: Theme.gold, filled: true)
                } else if shownNumber == 0 {
                    Chip(text: "Too slow", icon: "timer", color: Theme.danger)
                } else if locked {
                    Chip(text: "Locked in", icon: "checkmark", color: Theme.accent)
                } else if !revealing {
                    Chip(text: vm.phase == .picking && (!vm.isPassAndPlay || side == vm.activeSide) ? "Choosing…" : "Ready", color: Theme.textTertiary)
                }
            }
            .frame(height: 26)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(RadialGradient(colors: [tint.opacity(isMine ? 0.14 : 0.07), .clear],
                                             center: .center, startRadius: 0, endRadius: handSize * 1.1))
                )
        )
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(isMine ? Theme.accent.opacity(0.3) : Theme.stroke, lineWidth: 1))
        .animation(.spring(response: 0.35, dampingFraction: 0.65), value: shownNumber)
    }
}

/// The big call after each reveal: "Six!", "Out!", "Power Four!".
private struct ResultBanner: View {
    let ball: BallRecord
    @State private var settled = false

    var body: some View {
        let isOut = ball.event == .wicket
        let isBig = ball.event == .runs && ball.runs >= 4
        let fill: Color = isOut ? Theme.danger : (ball.runs >= 6 ? Theme.gold : (isBig ? Theme.accent : Theme.surfaceRaised))
        let text: Color = isOut ? .white : (isBig ? Theme.ink : Theme.textPrimary)
        VStack(spacing: 2) {
            Text(ball.headline)
                .font(.display(isBig || isOut ? 36 : 26, .black))
                .foregroundColor(text)
            Text(ball.detail)
                .font(.ui(13, .bold))
                .foregroundColor(text.opacity(0.75))
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(fill))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.25), lineWidth: 1))
        .shadow(color: fill.opacity(0.55), radius: 24, y: 8)
        .rotationEffect(.degrees(settled ? -3 : -12))
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { settled = true }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Over strip

private struct OverStrip: View {
    let innings: InningsState

    var body: some View {
        let balls = Array(innings.balls.suffix(6))
        HStack(spacing: 6) {
            Text("Last 6 balls")
                .font(.ui(13, .semibold))
                .foregroundColor(Theme.textTertiary)
            Spacer()
            ForEach(0..<6, id: \.self) { index in
                let ball = index < balls.count ? balls[index] : nil
                let tone = ball.map { BallChip.Tone(label: $0.shortLabel) }
                Text(ball?.shortLabel ?? "")
                    .font(.number(13, .heavy))
                    .foregroundColor(tone?.foreground ?? Theme.textTertiary)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(tone?.background ?? .clear))
                    .overlay(Circle().stroke(tone?.stroke ?? .clear, lineWidth: 1))
                    .overlay(Circle().stroke(ball == nil ? Theme.strokeStrong : .clear, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                    .scaleEffect(ball == nil ? 0.9 : 1)
                    .animation(.spring(response: 0.35, dampingFraction: 0.55), value: ball?.id)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last balls: " + balls.map { BallChip.spoken($0.shortLabel) }.joined(separator: ", "))
    }
}

// MARK: - Controls

private struct ControlDeck: View {
    @ObservedObject var vm: MatchViewModel
    let state: MatchState

    private var side: PlayerSide { vm.padSide }
    private var role: Role { state.role(of: side) }
    private var canPick: Bool { vm.phase == .picking && vm.shieldFor == nil }
    private var roleColor: Color { role == .bat ? Theme.accent : Theme.green }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                if vm.showsShotClock {
                    ShotClockRing(deadline: vm.timerDeadline, duration: vm.timerDuration)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(promptTitle)
                        .font(.ui(17, .bold))
                        .foregroundColor(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(promptSubtitle)
                        .font(.ui(13, .semibold))
                        .foregroundColor(armed && canPick ? Theme.gold : Theme.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                powerButton
            }
            HStack(spacing: 8) {
                ForEach(1...6, id: \.self) { number in
                    NumberKey(
                        number: number,
                        selected: vm.lockedNumber == number && !vm.isPassAndPlay,
                        enabled: canPick,
                        tint: armed ? Theme.gold : roleColor
                    ) {
                        vm.tapNumber(number)
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
            .stroke(armed && canPick ? Theme.gold.opacity(0.7) : Theme.stroke, lineWidth: armed && canPick ? 1.5 : 1))
        .animation(.easeInOut(duration: 0.2), value: armed)
    }

    private var promptTitle: String {
        switch vm.phase {
        case .picking:
            if vm.isPassAndPlay { return "\(vm.name(side)), \(role == .bat ? "your shot" : "your delivery")" }
            return role == .bat ? "Pick your shot" : "Pick your delivery"
        case .waiting: return vm.looksOnline ? "Locked in · waiting" : "Locked in"
        case .reveal: return "Reveal!"
        default: return "Get ready"
        }
    }

    private var promptSubtitle: String {
        if armed && canPick {
            return role == .bat ? "2x Power armed · tap a number" : "Yorker armed · covers n and n+1"
        }
        let ballNo = "Ball \(MatchState.oversText(state.current.legalBalls + (state.isFinished ? 0 : 1)))"
        return role == .bat ? "\(ballNo) · dodge their number" : "\(ballNo) · match to bowl them"
    }

    /// Power is armed and not yet spent (it stays "armed" in the model until the next ball).
    private var armed: Bool { vm.powerArmed && state.powerAvailable(for: side) }

    @ViewBuilder
    private var powerButton: some View {
        let available = state.powerAvailable(for: side)
        let armed = self.armed
        let title = role == .bat ? "2x Power Shot" : "Yorker Trap"
        Button {
            vm.togglePower()
        } label: {
            VStack(spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: role == .bat ? "bolt.fill" : "scope")
                        .font(.system(size: 12, weight: .black))
                    Text(role == .bat ? "2x Power" : "Yorker")
                        .font(.ui(13, .heavy))
                }
                Text(available ? (armed ? "Armed" : "1 left") : "Used")
                    .font(.ui(10, .bold))
                    .opacity(0.8)
            }
            .fixedSize()
            .foregroundColor(armed ? Theme.ink : (available ? Theme.gold : Theme.textTertiary))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(armed ? Theme.gold : Theme.gold.opacity(available ? 0.12 : 0.04))
            )
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(available ? Theme.gold.opacity(0.55) : Theme.stroke, lineWidth: 1))
            .shadow(color: Theme.gold.opacity(armed ? 0.6 : 0), radius: 12)
        }
        .buttonStyle(PressableStyle(scale: 0.92))
        .accessibilityLabel(available ? "\(title) (1)" : "\(title) used")
        .disabled(!available || !canPick)
        .opacity(canPick || armed ? 1 : 0.55)
    }
}

struct NumberKey: View {
    let number: Int
    var selected = false
    var enabled = true
    var tint: Color = Theme.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("\(number)")
                .font(.number(26, .heavy))
                .foregroundColor(selected ? Theme.ink : Theme.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 60)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(selected ? tint : Theme.surfaceRaised)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(LinearGradient(colors: [.white.opacity(selected ? 0.25 : 0.06), .clear],
                                                     startPoint: .top, endPoint: .center))
                        )
                )
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(selected ? tint : (enabled ? tint.opacity(0.35) : Theme.stroke), lineWidth: 1))
                .shadow(color: selected ? tint.opacity(0.5) : .clear, radius: 10)
        }
        .buttonStyle(KeyPressStyle())
        .disabled(!enabled)
        .opacity(enabled || selected ? 1 : 0.4)
        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: selected)
    }
}

struct KeyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .offset(y: configuration.isPressed ? 2 : 0)
            .animation(.spring(response: 0.18, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

struct ShotClockRing: View {
    let deadline: Date?
    let duration: Double
    var size: CGFloat = 46

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.05)) { context in
            let remaining = deadline.map { max(0, $0.timeIntervalSince(context.date)) } ?? 0
            let progress = duration > 0 ? remaining / duration : 0
            let urgent = deadline != nil && remaining <= 2
            ZStack {
                Circle().stroke(Theme.surfaceRaised, lineWidth: 5)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(urgent ? Theme.danger : Theme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: (urgent ? Theme.danger : Theme.accent).opacity(0.5), radius: 4)
                Text(deadline == nil ? "–" : "\(Int(remaining.rounded(.up)))")
                    .font(.number(17, .black))
                    .foregroundColor(urgent ? Theme.danger : Theme.textPrimary)
            }
            .frame(width: size, height: size)
            .scaleEffect(urgent && Int(remaining * 4) % 2 == 0 ? 1.06 : 1)
        }
        .accessibilityLabel("Shot clock")
    }
}

struct SoundToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        CircleIconButton(icon: isOn ? "speaker.wave.2.fill" : "speaker.slash.fill",
                         accessibility: isOn ? "Mute sound" : "Unmute sound", size: 40) {
            isOn.toggle()
        }
    }
}

// MARK: - Reactions

/// The emoji row that drops down from the reactions button.
private struct ReactionTray: View {
    let coolingDown: Bool
    let onSend: (Reaction) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Reaction.allCases) { reaction in
                Button {
                    onSend(reaction)
                } label: {
                    Text(reaction.emoji)
                        .font(.system(size: 28))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle(scale: 0.8))
                .disabled(coolingDown)
                .accessibilityLabel("Send \(reaction.title)")
            }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: 380)
        .background(Capsule().fill(Theme.surfaceRaised))
        .overlay(Capsule().stroke(Theme.strokeStrong, lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
        .opacity(coolingDown ? 0.6 : 1)
    }
}

/// Emoji floating up on the sender's side: yours on the left, your rival's on the right
/// (the same sides as the hands).
private struct ReactionLayer: View {
    let bubbles: [MatchViewModel.ReactionBubble]
    let localSide: PlayerSide
    let opponentName: String

    var body: some View {
        GeometryReader { geo in
            ForEach(Array(bubbles.enumerated()), id: \.element.id) { index, bubble in
                let mine = bubble.side == localSide
                FloatingReaction(reaction: bubble.reaction, caption: mine ? "You" : opponentName,
                                 tint: mine ? Theme.accent : Theme.cream)
                    .position(x: geo.size.width * (mine ? 0.28 : 0.72) + CGFloat(index % 3 - 1) * 18,
                              y: geo.size.height * 0.6)
            }
        }
    }
}

private struct FloatingReaction: View {
    let reaction: Reaction
    let caption: String
    let tint: Color
    @State private var popped = false
    @State private var risen = false

    var body: some View {
        VStack(spacing: 5) {
            Text(reaction.emoji)
                .font(.system(size: 42))
                .frame(width: 70, height: 70)
                .background(Circle().fill(Theme.surfaceRaised))
                .overlay(Circle().stroke(tint.opacity(0.8), lineWidth: 2))
                .shadow(color: tint.opacity(0.35), radius: 14)
            Text(caption)
                .font(.ui(11, .bold))
                .foregroundColor(tint)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Theme.ink.opacity(0.85)))
        }
        .scaleEffect(popped ? 1 : 0.3)
        .offset(y: risen ? -200 : 0)
        .opacity(risen ? 0 : 1)
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { popped = true }
            withAnimation(.easeIn(duration: 1.9).delay(0.6)) { risen = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caption): \(reaction.title)")
    }
}

// MARK: - Overlays

struct PassDeviceShield: View {
    let name: String
    var tint: Color = Theme.green
    let onReady: () -> Void

    @State private var wobble = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            AppBackground(glow: Theme.green)
            VStack(spacing: 20) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 46, weight: .bold))
                    .foregroundColor(Theme.ink)
                    .frame(width: 108, height: 108)
                    .background(Circle().fill(MatchMode.passAndPlay.style.gradient))
                    .shadow(color: Theme.green.opacity(0.5), radius: 30)
                    .rotationEffect(.degrees(wobble ? 8 : -8))
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: wobble)
                Text("No peeking!")
                    .font(.ui(15, .bold))
                    .foregroundColor(Theme.green)
                Text("Pass the phone to \(name)")
                    .font(.display(30, .black))
                    .foregroundColor(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                Text("Numbers stay hidden until both players have picked.")
                    .font(.ui(15))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                Button("I'm \(name) — ready", action: onReady)
                    .buttonStyle(PrimaryButtonStyle(tint: tint))
                    .padding(.top, 10)
            }
            .padding(.horizontal, 32)
        }
        .onAppear { wobble = true }
    }
}

struct BannerOverlay: View {
    let kicker: String
    let title: String
    let lines: [String]
    var tint: Color = Theme.accent

    @State private var shown = false

    var body: some View {
        ZStack {
            Theme.background.opacity(0.88).ignoresSafeArea()
            VStack(spacing: 14) {
                Chip(text: kicker, color: tint, filled: true)
                Text(title)
                    .font(.display(40, .black))
                    .foregroundColor(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .scaleEffect(shown ? 1 : 0.7)
                ForEach(lines, id: \.self) { line in
                    Text(line)
                        .font(.ui(16, .semibold))
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(28)
            .opacity(shown ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.65)) { shown = true }
        }
    }
}
