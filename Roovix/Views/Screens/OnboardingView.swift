import SwiftUI

/// Three-screen first-launch onboarding (PRD §3.2).
struct OnboardingView: View {
    @EnvironmentObject private var appState: AppState
    @State private var page = 0

    private let pageCount = 3
    private let tints: [Color] = [Theme.accent, Theme.gold, Theme.violet]

    var body: some View {
        ZStack {
            AppBackground(glow: tints[page])
                .animation(.easeInOut(duration: 0.5), value: page)
            VStack(spacing: 0) {
                header
                TabView(selection: $page) {
                    OnboardingPage(
                        title: "Pick 1 to 6.\nOutsmart your rival.",
                        copy: "You both throw a number at once. Different numbers score runs. The same number is out."
                    ) { RulesDemo() }
                        .tag(0)
                    OnboardingPage(
                        title: "Mind games,\nnot just luck.",
                        copy: "Once an innings, double your runs with a Power Shot, or trap two numbers with a Yorker."
                    ) { PowerMovesVisual() }
                        .tag(1)
                    OnboardingPage(
                        title: "Two-minute matches,\nanywhere.",
                        copy: "Play live rivals, invite friends with a code, practise solo, or pass the phone around."
                    ) { ModesVisual() }
                        .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                footer
            }
        }
    }

    private var header: some View {
        HStack {
            Spacer()
            Button("Skip") { appState.finishOnboarding() }
                .font(.ui(15, .semibold))
                .foregroundColor(Theme.textSecondary)
        }
        .frame(minHeight: 24)
        .padding(.horizontal, 22)
        .padding(.top, 12)
    }

    private var footer: some View {
        VStack(spacing: 20) {
            HStack(spacing: 6) {
                ForEach(0..<pageCount, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? tints[page] : Theme.strokeStrong)
                        .frame(width: index == page ? 26 : 8, height: 8)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: page)

            Button {
                Haptics.shared.tap()
                if page < pageCount - 1 {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { page += 1 }
                } else {
                    appState.finishOnboarding()
                }
            } label: {
                HStack(spacing: 8) {
                    Text(page < pageCount - 1 ? "Next" : "Let's play")
                    Image(systemName: "arrow.right")
                }
            }
            .buttonStyle(PrimaryButtonStyle(tint: tints[page]))
            .animation(.easeInOut(duration: 0.3), value: page)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 20)
    }
}

private struct OnboardingPage<Visual: View>: View {
    let title: String
    let copy: String
    @ViewBuilder var visual: Visual

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 8)
            visual
                .frame(maxWidth: .infinity)
                .frame(height: 290)
                .cardStyle(padding: 0, radius: 30)
                .padding(.horizontal, 22)
            VStack(spacing: 12) {
                Text(title)
                    .font(.display(32, .black))
                    .foregroundColor(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                Text(copy)
                    .font(.ui(16))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)
            Spacer(minLength: 8)
        }
    }
}

// MARK: - Visuals

private struct PowerMovesVisual: View {
    @State private var glow = false

    var body: some View {
        HStack(spacing: 12) {
            powerCard(icon: "bolt.fill", color: Theme.accent, title: "2x Power Shot", who: "Batting",
                      line: "Throw 6, score 12")
            powerCard(icon: "scope", color: Theme.green, title: "Yorker Trap", who: "Bowling",
                      line: "Throw 4, trap 4 and 5")
        }
        .padding(18)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { glow = true }
        }
    }

    private func powerCard(icon: String, color: Color, title: String, who: String, line: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .black))
                .foregroundColor(Theme.ink)
                .frame(width: 56, height: 56)
                .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(color))
                .shadow(color: color.opacity(glow ? 0.8 : 0.2), radius: glow ? 20 : 6)
                .scaleEffect(glow ? 1.05 : 1)
            Text(title).font(.ui(17, .heavy)).foregroundColor(Theme.textPrimary)
            Text(who).font(.ui(13, .bold)).foregroundColor(color)
            Text(line).font(.ui(14)).foregroundColor(Theme.textSecondary)
            Spacer(minLength: 0)
            Chip(text: "Once per innings", color: color)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surfaceRaised.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(color.opacity(glow ? 0.6 : 0.2), lineWidth: 1))
    }
}

private struct ModesVisual: View {
    @State private var shown = false

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(MatchMode.allCases.enumerated()), id: \.element) { index, mode in
                HStack(spacing: 12) {
                    ModeBadge(mode: mode, size: 38)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(mode.style.title).font(.ui(15, .bold)).foregroundColor(Theme.textPrimary)
                        Text(mode.style.tagline).font(.ui(12)).foregroundColor(Theme.textSecondary).lineLimit(1)
                    }
                    Spacer()
                    Chip(text: mode.style.availability, color: mode.style.color)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surfaceRaised.opacity(0.6)))
                .offset(x: shown ? 0 : 60)
                .opacity(shown ? 1 : 0)
                .animation(.spring(response: 0.55, dampingFraction: 0.75).delay(Double(index) * 0.08), value: shown)
            }
        }
        .padding(16)
        .onAppear { shown = true }
        .onDisappear { shown = false }
    }
}
