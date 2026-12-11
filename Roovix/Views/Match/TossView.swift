import SwiftUI

struct TossView: View {
    @ObservedObject var vm: MatchViewModel

    private var actor: PlayerSide { vm.isPassAndPlay ? vm.activeSide : vm.localSide }
    private var tint: Color { vm.mode.style.color }

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                Chip(text: "The toss", icon: "circle.lefthalf.filled", color: tint)
                Text(title)
                    .font(.display(32, .black))
                    .foregroundColor(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(title)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                Text(subtitle)
                    .font(.ui(15))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8)

            hands
                .frame(height: 190)

            controls
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: vm.tossStep)
    }

    // MARK: Copy

    private var title: String {
        switch vm.tossStep {
        case .call: return vm.isPassAndPlay ? "\(vm.name(.p1)), call it" : "Odd or even?"
        case .pick: return vm.isPassAndPlay ? "\(vm.name(actor)), pick 1–6" : "Throw a number"
        case .waiting: return "Locked in"
        case .reveal:
            guard let outcome = vm.tossOutcome else { return "" }
            return "\(outcome.callerNumber) + \(outcome.otherNumber) = \(outcome.sum)"
        case .decide: return vm.isPassAndPlay ? "\(vm.name(actor)) won the toss!" : "You won the toss!"
        case .waitingDecision: return "\(vm.label(vm.localSide.other)) won the toss"
        case let .decided(role):
            guard let winner = vm.tossOutcome?.winner else { return "" }
            let who = vm.label(winner)
            return "\(who) chose to \(role == .bat ? "bat" : "bowl")"
        }
    }

    private var subtitle: String {
        switch vm.tossStep {
        case .call:
            return "Pick odd or even, then you both throw 1–6. If the total matches your call, you choose to bat or bowl."
        case .pick:
            if let call = vm.tossCall {
                let caller = vm.label(.p1)
                return "\(caller) called \(call.title.lowercased())."
            }
            return "Waiting for the call…"
        case .waiting:
            return "Waiting for \(vm.label(vm.localSide.other))…"
        case .reveal:
            guard let outcome = vm.tossOutcome else { return "" }
            let winner = vm.label(outcome.winner)
            return "That's \(outcome.parity.title.lowercased()), so \(winner == "You" ? "you win" : "\(winner) wins") the toss."
        case .decide:
            return "Bat first and set a target, or bowl first and chase it?"
        case .waitingDecision:
            return "They're choosing to bat or bowl…"
        case .decided:
            return "Let's play."
        }
    }

    // MARK: Visuals

    private var hands: some View {
        let outcome = vm.tossOutcome
        let showNumbers = outcome != nil && vm.tossStep != .call && vm.tossStep != .pick && vm.tossStep != .waiting
        let left: PlayerSide = vm.isPassAndPlay ? .p1 : vm.localSide
        return HStack(spacing: 30) {
            VStack(spacing: 10) {
                PumpingHand(number: showNumbers ? outcome?.number(of: left) : nil, tint: Theme.accent, size: 100,
                            pumping: vm.tossStep == .waiting || vm.tossStep == .pick)
                Text(vm.label(left)).font(.ui(14, .bold)).foregroundColor(Theme.accent)
            }
            VStack(spacing: 10) {
                PumpingHand(number: showNumbers ? outcome?.number(of: left.other) : nil, tint: Theme.cream, size: 100,
                            pumping: vm.tossStep == .waiting || vm.tossStep == .pick)
                    .scaleEffect(x: -1, y: 1)
                Text(vm.label(left.other)).font(.ui(14, .bold)).foregroundColor(Theme.textPrimary)
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        switch vm.tossStep {
        case .call:
            VStack(spacing: 14) {
                if vm.looksOnline { clock }
                HStack(spacing: 12) {
                    Button("Odd") { vm.chooseCall(.odd) }
                        .buttonStyle(PrimaryButtonStyle(tint: tint, height: 64))
                    Button("Even") { vm.chooseCall(.even) }
                        .buttonStyle(PrimaryButtonStyle(tint: Theme.cream, height: 64))
                }
            }
        case .pick:
            VStack(spacing: 14) {
                if vm.looksOnline { clock }
                HStack(spacing: 8) {
                    ForEach(1...6, id: \.self) { number in
                        NumberKey(number: number, enabled: vm.shieldFor == nil, tint: tint) { vm.pickTossNumber(number) }
                    }
                }
            }
        case .decide:
            VStack(spacing: 14) {
                if vm.looksOnline { clock }
                HStack(spacing: 12) {
                    Button {
                        vm.decide(.bat)
                    } label: {
                        Label("Bat first", systemImage: "figure.cricket")
                    }
                    .buttonStyle(PrimaryButtonStyle(tint: Theme.accent, height: 64))
                    Button {
                        vm.decide(.bowl)
                    } label: {
                        Label("Bowl first", systemImage: "cricket.ball.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle(tint: Theme.green, height: 64))
                }
            }
        case .waiting, .waitingDecision:
            VStack(spacing: 12) {
                WaitingDots(color: tint)
                if let notice = vm.notice {
                    Text(notice).font(.ui(13, .semibold)).foregroundColor(Theme.textSecondary)
                }
            }
            .frame(height: 64)
        default:
            Color.clear.frame(height: 64)
        }
    }

    private var clock: some View {
        ShotClockRing(deadline: vm.timerDeadline, duration: vm.timerDuration, size: 44)
    }
}
