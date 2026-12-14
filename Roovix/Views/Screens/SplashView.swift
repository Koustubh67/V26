import SwiftUI

/// Splash that stays up while Firebase starts: anonymous sign-in and Remote Config, plus the
/// company page when it is switched on (PRD §3.1). It plays for at least `minimumDuration`; if
/// Firebase or the page is slower, a small spinner shows until they are ready, within the limits
/// in `AppState` (`signInTimeout`, `launchConfigTimeout`, `portalLoadTimeout`), so an offline
/// launch never hangs here.
struct SplashView: View {
    /// Same size and spot as the launch screen's `LaunchIcon` (centred on the whole screen), so
    /// the icon doesn't move when the splash takes over from iOS's launch screen.
    static let iconSize: CGFloat = 140
    /// Long enough for the icon pop and the title to finish animating. The company page usually
    /// loads within this time, since it starts loading as the splash appears.
    static let minimumDuration: TimeInterval = 1.2

    @EnvironmentObject private var appState: AppState
    @State private var pop = false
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

            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(flash ? 0.35 : 0))
                    .frame(width: 280, height: 280)
                    .blur(radius: 60)

                Image("LaunchIcon")
                    .resizable()
                    .frame(width: Self.iconSize, height: Self.iconSize)
                    .scaleEffect(pop ? 1.06 : 1)
                    .accessibilityHidden(true)
                    // Hangs below the icon without moving it off the launch screen's spot.
                    .overlay(alignment: .top) {
                        title
                            .fixedSize()
                            .offset(y: Self.iconSize + 30)
                    }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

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
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                Haptics.shared.impact(.heavy)
                SoundEngine.shared.play(.bat, volume: 0.7)
                withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { pop = true }
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6).delay(0.15)) { pop = false }
                withAnimation(.easeOut(duration: 0.25)) { flash = true }
                withAnimation(.easeIn(duration: 0.6).delay(0.25)) { flash = false }
            }
            withAnimation(.spring(response: 0.55, dampingFraction: 0.75).delay(0.55)) { showTitle = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.minimumDuration) {
                appState.finishSplash()
            }
        }
    }

    private var title: some View {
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
}
