import SwiftUI

@MainActor
final class AppState: ObservableObject {
    enum Stage: Equatable {
        case splash
        /// Company page from Remote Config, shown between the splash and the game.
        case portal(PortalConfig)
        case onboarding
        case main
    }
    enum Tab: Hashable { case play, matches, profile }

    enum SetupSheet: String, Identifiable {
        case solo, passAndPlay, friendsHost, friendsJoin
        var id: String { rawValue }
    }

    struct ActiveFlow: Identifiable {
        enum Kind {
            case match(MatchSetup)
            case online(OnlineFlow)
        }

        let id = UUID()
        let kind: Kind
    }

    @Published var stage: Stage = .splash
    /// The splash animation has finished but Remote Config is still loading.
    @Published private(set) var isFinishingLaunch = false
    @Published var tab: Tab = .play
    @Published var setupSheet: SetupSheet?
    @Published var activeFlow: ActiveFlow?

    /// Flow to launch once the current setup sheet has finished dismissing.
    private var pendingFlow: ActiveFlow?
    private var pendingJoinCode: String?

    /// Remote Config fetch started at launch, so it loads while the splash plays.
    private var launchConfig: Task<PortalConfig?, Never>?
    /// Longest the launch waits for Remote Config before carrying on with the values from the
    /// last launch.
    private static let launchConfigTimeout: TimeInterval = 4
    /// A fresh install has no earlier values to fall back on, and its first fetch is slower,
    /// so it may wait longer (offline fails fast, so only a slow connection waits this long).
    private static let firstLaunchConfigTimeout: TimeInterval = 10

    /// Starts the backend session (anonymous sign-in), fetches Remote Config and warms up
    /// audio/haptics while the splash animation plays.
    func bootstrap() {
        FirebaseService.shared.start()
        SoundEngine.shared.start()
        Haptics.shared.prepare()
        if launchConfig == nil {
            launchConfig = Task {
                await RemoteConfigService.shared.loadPortal(timeout: Self.launchConfigTimeout,
                                                            firstFetchTimeout: Self.firstLaunchConfigTimeout)
            }
        }
    }

    /// Called when the splash animation ends. Waits for Remote Config if it hasn't arrived yet,
    /// then shows the company page when it is switched on, or goes straight into the app.
    func finishSplash() {
        guard stage == .splash, !isFinishingLaunch else { return }
        isFinishingLaunch = true
        Task {
            let portal = await launchConfig?.value
            isFinishingLaunch = false
            guard stage == .splash else { return }
            if let portal {
                withAnimation(.easeInOut(duration: 0.35)) { stage = .portal(portal) }
            } else {
                enterApp()
            }
        }
    }

    /// Continue on the company page.
    func finishPortal() {
        guard case .portal = stage else { return }
        enterApp()
    }

    private func enterApp() {
        withAnimation(.easeInOut(duration: 0.35)) {
            stage = AppSettings.shared.hasOnboarded ? .main : .onboarding
        }
        consumePendingJoin()
    }

    func finishOnboarding() {
        AppSettings.shared.hasOnboarded = true
        withAnimation(.easeInOut(duration: 0.35)) { stage = .main }
        consumePendingJoin()
    }

    /// After Delete My Data: close everything and show onboarding, like a first launch.
    func startOver() {
        setupSheet = nil
        activeFlow = nil
        pendingFlow = nil
        pendingJoinCode = nil
        tab = .play
        withAnimation(.easeInOut(duration: 0.35)) { stage = .onboarding }
    }

    // MARK: Launching games

    func launch(_ kind: ActiveFlow.Kind) {
        let flow = ActiveFlow(kind: kind)
        if setupSheet != nil {
            pendingFlow = flow
            setupSheet = nil
        } else {
            activeFlow = flow
        }
    }

    func setupSheetDismissed() {
        if let flow = pendingFlow {
            pendingFlow = nil
            activeFlow = flow
        }
    }

    func closeFlow() {
        activeFlow = nil
    }

    func restartQuickMatch() {
        replaceFlow(with: .online(.quickMatch))
    }

    /// Leaves a quiet online search for an offline Super Over against Legend.
    func playSoloInstead() {
        replaceFlow(with: .match(MatchSetup(kind: .ai(.legend), format: .quickBlitz)))
    }

    /// Dismisses the current full-screen flow, then presents `kind` once the cover has closed.
    private func replaceFlow(with kind: ActiveFlow.Kind) {
        activeFlow = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.activeFlow = ActiveFlow(kind: kind)
        }
    }

    // MARK: Deep links — handcricket://join/123456 or handcricket://join?code=123456

    func handle(url: URL) {
        guard url.scheme == "handcricket", url.host == "join" else { return }
        let fromPath = url.pathComponents.first { $0.count == 6 && $0.allSatisfy(\.isNumber) }
        let fromQuery = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "code" }?.value
        guard let code = fromPath ?? fromQuery, code.count == 6 else { return }
        pendingJoinCode = code
        consumePendingJoin()
    }

    private func consumePendingJoin() {
        guard stage == .main, let code = pendingJoinCode, activeFlow == nil else { return }
        pendingJoinCode = nil
        launch(.online(.joinRoom(code)))
    }

    static func inviteMessage(code: String) -> String {
        "🏏 I challenge you to Hand Cricket Pro! Join my room with code \(code)\nhandcricket://join/\(code)"
    }
}
