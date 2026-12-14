import SwiftUI

@MainActor
final class AppState: ObservableObject {
    enum Stage: Equatable {
        case splash
        /// Company page from Remote Config (`portalModel`), shown between the splash and the game.
        case portal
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
    /// The splash animation has finished but Remote Config or the company page is still loading.
    @Published private(set) var isFinishingLaunch = false
    @Published var tab: Tab = .play
    @Published var setupSheet: SetupSheet?
    @Published var activeFlow: ActiveFlow?
    /// Company page, created as soon as Remote Config switches it on. The root view mounts it
    /// underneath the splash, so the page downloads and draws while the splash is still showing.
    @Published private(set) var portalModel: PortalViewModel?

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
    /// Longest the splash stays up waiting for the company page, counted from when the page
    /// starts loading. A slower page then finishes loading on screen, under its own spinner.
    private static let portalLoadTimeout: TimeInterval = 6
    /// When the splash stops waiting for the company page.
    private var portalReadyDeadline = Date.distantPast
    /// Longest the splash waits for anonymous sign-in, counted from launch. Runs alongside the
    /// Remote Config fetch, so it only adds time when sign-in is the slower of the two.
    private static let signInTimeout: TimeInterval = 5
    /// When the splash stops waiting for sign-in.
    private var signInDeadline = Date.distantPast
    /// Company page that hit an unrecoverable error this launch.
    private var failedPortal: PortalConfig?

    /// Starts the backend session (anonymous sign-in), fetches Remote Config and warms up
    /// audio/haptics while the splash animation plays.
    func bootstrap() {
        if signInDeadline == .distantPast { signInDeadline = Date().addingTimeInterval(Self.signInTimeout) }
        FirebaseService.shared.start()
        SoundEngine.shared.start()
        Haptics.shared.prepare()
        if launchConfig == nil {
            launchConfig = Task {
                let service = RemoteConfigService.shared
                // Last launch's page starts loading at once, behind the splash, while the latest
                // values are fetched. A fresh install has none, so it waits for the fetch.
                if let cached = await service.cachedPortal() {
                    loadPortalBehindSplash(cached)
                }
                let portal = await service.loadPortal(timeout: Self.launchConfigTimeout,
                                                      firstFetchTimeout: Self.firstLaunchConfigTimeout)
                // The latest values win: they may switch the page off or change its address.
                if portal != portalModel?.config {
                    if let portal {
                        loadPortalBehindSplash(portal)
                    } else if stage == .splash {
                        portalModel = nil
                    }
                }
                return portal
            }
        }
    }

    /// Mounts the company page underneath the splash so it loads and draws before the splash lifts.
    private func loadPortalBehindSplash(_ portal: PortalConfig) {
        // A page that already failed this launch isn't tried again (the fetch can repeat it).
        guard stage == .splash, portal != failedPortal else { return }
        portalReadyDeadline = Date().addingTimeInterval(Self.portalLoadTimeout)
        let model = PortalViewModel(config: portal)
        model.onUnrecoverableError = { [weak self, weak model] in
            guard let self, let model else { return }
            self.closePortalAfterError(model)
        }
        portalModel = model
    }

    /// The company page hit an unrecoverable error (HTTP 5xx, offline, DNS, TLS, timeout): close it
    /// and carry on into the app. Behind the splash, the splash then lifts straight into the app.
    private func closePortalAfterError(_ model: PortalViewModel) {
        guard portalModel === model else { return }
        failedPortal = model.config
        switch stage {
        case .splash:
            portalModel = nil
        case .portal:
            enterApp()
        case .onboarding, .main:
            break
        }
    }

    /// Called when the splash animation ends. Waits until Firebase is ready: anonymous sign-in (up
    /// to `signInTimeout`), Remote Config and, when the company page is switched on, the page's
    /// first load (up to `portalLoadTimeout`). Then lifts the splash to reveal the page, or goes
    /// straight into the app.
    func finishSplash() {
        guard stage == .splash, !isFinishingLaunch else { return }
        isFinishingLaunch = true
        Task {
            await FirebaseService.shared.waitForSignIn(timeout: signInDeadline.timeIntervalSinceNow)
            _ = await launchConfig?.value
            if let portalModel {
                await portalModel.waitForFirstLoad(timeout: portalReadyDeadline.timeIntervalSinceNow)
            }
            isFinishingLaunch = false
            guard stage == .splash else { return }
            if portalModel != nil {
                withAnimation(.easeInOut(duration: 0.35)) { stage = .portal }
            } else {
                enterApp()
            }
        }
    }

    private func enterApp() {
        withAnimation(.easeInOut(duration: 0.35)) {
            portalModel = nil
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

    // MARK: Deep links — roovix://join/123456 or roovix://join?code=123456

    func handle(url: URL) {
        guard url.scheme == "roovix", url.host == "join" else { return }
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
        "🏏 I challenge you to Roovix! Join my room with code \(code)\nroovix://join/\(code)"
    }
}
