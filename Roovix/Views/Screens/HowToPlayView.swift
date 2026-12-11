import SwiftUI

/// The rules, opened from the ⓘ buttons. Short steps with live demos instead of a wall of text.
struct HowToPlayView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("How to play")
                    .font(.display(28, .black))
                    .foregroundColor(Theme.textPrimary)
                Spacer()
                CircleIconButton(icon: "xmark", accessibility: "Close", size: 38) { dismiss() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 8)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 28) {
                    RulesDemo()
                        .frame(height: 236)
                        .cardStyle(padding: 0)
                        .appear(0)

                    steps.appear(1)
                    handSigns.appear(2)
                    powers.appear(3)
                    extras.appear(4)
                    formats.appear(5)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .background(AppBackground())
    }

    // MARK: Basics

    private var steps: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: "The basics")
            step(1, "Throw a number", "You and your rival each pick a number from 1 to 6 at the same moment.")
            step(2, "Score, or you're out", "Different numbers: the batter scores the number they threw. Same number: the batter is out.")
            step(3, "Swap and chase", "When the first innings ends, you swap. The second batter needs one run more than the first to win.")
        }
    }

    private func step(_ number: Int, _ title: String, _ copy: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.number(16, .black))
                .foregroundColor(Theme.ink)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Theme.accent))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.ui(17, .bold)).foregroundColor(Theme.textPrimary)
                Text(copy).font(.ui(15)).foregroundColor(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Hand signs

    private var handSigns: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Hand signs")
            Text("Fingers count 1 to 5. A thumbs-up is 6.")
                .font(.ui(15))
                .foregroundColor(Theme.textSecondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(1...6, id: \.self) { number in
                    VStack(spacing: 8) {
                        HandGlyph(number: number, tint: number == 6 ? Theme.gold : Theme.accent, size: 44,
                                  outlineColor: Theme.surface)
                            .frame(height: 56)
                        Text("\(number)")
                            .font(.number(18))
                            .foregroundColor(Theme.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(number == 6 ? "Thumbs up means 6" : "\(number) finger\(number == 1 ? "" : "s") means \(number)")
                }
            }
        }
    }

    // MARK: Powers

    private var powers: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Power moves")
            Text("Each player gets one per innings. Use it at the right moment.")
                .font(.ui(15))
                .foregroundColor(Theme.textSecondary)
            HStack(alignment: .top, spacing: 12) {
                powerCard(icon: "bolt.fill", color: Theme.accent, title: "2x Power Shot", who: "When batting",
                          copy: "Doubles your runs on that ball. A 6 becomes 12. You're still out if numbers match.")
                powerCard(icon: "scope", color: Theme.green, title: "Yorker Trap", who: "When bowling",
                          copy: "Covers your number and the next one. Throw 4 to trap 4 and 5. A 6 traps 6 and 5.")
            }
        }
    }

    private func powerCard(icon: String, color: Color, title: String, who: String, copy: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .black))
                .foregroundColor(Theme.ink)
                .frame(width: 42, height: 42)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(color))
            Text(title).font(.ui(16, .bold)).foregroundColor(Theme.textPrimary)
            Text(who).font(.ui(12, .bold)).foregroundColor(color)
            Text(copy).font(.ui(13)).foregroundColor(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .cardStyle(padding: 14, radius: 20, tint: color)
    }

    // MARK: Extras

    private var extras: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Good to know")
            tip(icon: "eye.fill", color: Theme.violet, title: "Read your rival",
                copy: "During a match you can see your rival's last three numbers. Spot a habit, then use it.")
            tip(icon: "timer", color: Theme.sky, title: "Shot clock",
                copy: "Online, you have 5 seconds per ball. A batter who runs out of time gets a dot ball (two in a row loses the match). A bowler who runs out of time gives away a wide, worth 1 run.")
            tip(icon: "flag.checkered", color: Theme.gold, title: "Winning",
                copy: "Set a big target and defend it, or chase it down before you run out of balls or wickets.")
            tip(icon: "face.smiling", color: Theme.green, title: "Tease your rival",
                copy: "In online matches, tap the smiley at the top to throw an emoji. Keep it friendly!")
            tip(icon: "bolt.fill", color: Theme.accent, title: "No long waits",
                copy: "Quick Match pairs you with someone who's searching. When it's quiet, a stand-in player steps in after a few seconds so you can start right away.")
        }
    }

    private func tip(icon: String, color: Color, title: String, copy: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(color)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(color.opacity(0.15)))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.ui(16, .bold)).foregroundColor(Theme.textPrimary)
                Text(copy).font(.ui(14)).foregroundColor(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Formats

    private var formats: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Match lengths")
            ForEach(MatchFormat.all) { format in
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(format.title).font(.ui(16, .bold)).foregroundColor(Theme.textPrimary)
                        Text(format.blurb).font(.ui(13)).foregroundColor(Theme.textSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(format.subtitle).font(.ui(13, .bold)).foregroundColor(Theme.textPrimary)
                        Text("about \(format.approxMinutes) min").font(.ui(12)).foregroundColor(Theme.textTertiary)
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
            }
        }
    }
}

/// Animated example rounds: a score, an out, and a power shot.
struct RulesDemo: View {
    private struct Scene {
        let batter: Int
        let bowler: Int
        let result: String
        let detail: String
        let isOut: Bool
    }

    private let scenes = [
        Scene(batter: 6, bowler: 2, result: "+6 runs", detail: "Different numbers, so the batter scores 6.", isOut: false),
        Scene(batter: 4, bowler: 4, result: "Out!", detail: "Same number. The batter is out.", isOut: true),
        Scene(batter: 3, bowler: 5, result: "+3 runs", detail: "Batter threw 3, so that's 3 runs.", isOut: false),
    ]

    @State private var index = 0
    @State private var revealed = false
    @State private var shake: CGFloat = 0
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        let scene = scenes[index % scenes.count]
        VStack(spacing: 14) {
            HStack(spacing: 34) {
                hand(label: "Batter", number: revealed ? scene.batter : nil, tint: Theme.accent)
                Text("vs")
                    .font(.ui(15, .bold))
                    .foregroundColor(Theme.textTertiary)
                hand(label: "Bowler", number: revealed ? scene.bowler : nil, tint: Theme.cream, mirrored: true)
            }
            .modifier(ShakeEffect(animatableData: shake))

            ZStack {
                if revealed {
                    VStack(spacing: 4) {
                        Text(scene.result)
                            .font(.display(22, .black))
                            .foregroundColor(scene.isOut ? .white : Theme.ink)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(scene.isOut ? Theme.danger : Theme.accent))
                        Text(scene.detail)
                            .font(.ui(13))
                            .foregroundColor(Theme.textSecondary)
                    }
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                } else {
                    Text("Both throw at the same time…")
                        .font(.ui(14, .semibold))
                        .foregroundColor(Theme.textTertiary)
                        .transition(.opacity)
                }
            }
            .frame(height: 58)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onReceive(timer) { _ in advance() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example: the batter scores their number unless both throw the same number, which is out.")
    }

    private func hand(label: String, number: Int?, tint: Color, mirrored: Bool = false) -> some View {
        VStack(spacing: 8) {
            PumpingHand(number: number, tint: tint, size: 72, pumping: number == nil, outlineColor: Theme.surface)
                .scaleEffect(x: mirrored ? -1 : 1, y: 1)
                .frame(height: 92)
            Text(label).font(.ui(13, .bold)).foregroundColor(tint)
        }
    }

    private func advance() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) {
            if revealed {
                revealed = false
                index += 1
            } else {
                revealed = true
            }
        }
        if revealed, scenes[index % scenes.count].isOut {
            shake = 0
            withAnimation(.linear(duration: 0.45)) { shake = 1 }
        }
    }
}
