import SwiftUI

/// 1.5–2s splash while Firebase signs in anonymously and Remote Config loads in the background
/// (PRD §3.1). If the config is slower than the animation, a small spinner shows until it arrives
/// (at most a few seconds; see `AppState.launchConfigTimeout`). When the company page is switched
/// on, it loads behind the splash, which stays up until the page is ready (at most
/// `AppState.portalLoadTimeout`).
struct SplashView: View {
    @EnvironmentObject private var appState: AppState
    @State private var clashed = false
    @State private var flash = false
    @State private var showTitle = false
    /// Starts on the plain launch-screen colour and fades the floodlights in, so the hand-off
    /// from iOS's launch screen is seamless.
    @State private var lightsOn = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            AppBackground()
                .opacity(lightsOn ? 1 : 0)

            Circle()
                .fill(Theme.accent.opacity(flash ? 0.4 : 0))
                .frame(width: 280, height: 280)
                .blur(radius: 60)

            VStack(spacing: 34) {
                HStack(spacing: clashed ? -8 : 100) {
                    HandGlyph(number: clashed ? 6 : nil, tint: Theme.accent, size: 88)
                        .rotationEffect(.degrees(clashed ? 8 : -16))
                    HandGlyph(number: clashed ? 2 : nil, tint: Theme.cream, size: 88)
                        .scaleEffect(x: -1, y: 1)
                        .rotationEffect(.degrees(clashed ? -8 : 16))
                }
                .frame(height: 124)

                VStack(spacing: 10) {
                    Text("Roovix")
                        .font(.display(40, .black))
                        .foregroundColor(Theme.textPrimary)
                    Text("HAND CRICKET")
                        .font(.display(15, .black))
                        .tracking(4)
                        .foregroundColor(Theme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Theme.accent))
                }
                .opacity(showTitle ? 1 : 0)
                .offset(y: showTitle ? 0 : 14)
                .scaleEffect(showTitle ? 1 : 0.94)
            }

            VStack {
                Spacer()
                ProgressView()
                    .tint(Theme.textSecondary)
                    .padding(.bottom, 56)
                    .opacity(appState.isFinishingLaunch ? 1 : 0)
                    // Fades in only if the wait is noticeable, so a fast launch shows no flicker.
                    .animation(appState.isFinishingLaunch ? .easeIn(duration: 0.3).delay(0.4) : .easeOut(duration: 0.15),
                               value: appState.isFinishingLaunch)
                    .accessibilityLabel("Loading")
            }
        }
        .onAppear {
            appState.bootstrap()

            withAnimation(.easeOut(duration: 0.45)) { lightsOn = true }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.25)) { clashed = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                Haptics.shared.impact(.heavy)
                SoundEngine.shared.play(.bat, volume: 0.7)
                withAnimation(.easeOut(duration: 0.25)) { flash = true }
                withAnimation(.easeIn(duration: 0.6).delay(0.25)) { flash = false }
            }
            withAnimation(.spring(response: 0.55, dampingFraction: 0.75).delay(0.55)) { showTitle = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                appState.finishSplash()
            }
        }
    }
}
