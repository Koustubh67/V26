import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FirebaseService.configure()
        return true
    }
}

@main
struct HandCricketApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .onOpenURL { appState.handle(url: $0) }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ZStack {
            // Same navy as the launch screen, so cross-fades between stages never show black.
            Theme.background.ignoresSafeArea()

            switch appState.stage {
            case .splash:
                SplashView()
                    .transition(.opacity)
            case let .portal(config):
                PortalView(config: config)
                    .transition(.opacity)
            case .onboarding:
                OnboardingView()
                    .transition(.opacity)
            case .main:
                MainTabView()
                    .transition(.opacity)
            }
        }
        .fullScreenCover(item: $appState.activeFlow) { flow in
            FlowContainer(flow: flow)
                .environmentObject(appState)
        }
    }
}

/// Hosts a launched game: either a local match or an online lobby that turns into a match.
struct FlowContainer: View {
    @EnvironmentObject private var appState: AppState
    let flow: AppState.ActiveFlow

    var body: some View {
        switch flow.kind {
        case let .match(setup):
            MatchView(setup: setup, onExit: appState.closeFlow)
        case let .online(onlineFlow):
            OnlineFlowView(flow: onlineFlow)
        }
    }
}
