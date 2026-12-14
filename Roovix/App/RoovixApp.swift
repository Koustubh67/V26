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
struct RoovixApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    init() {
        LaunchOptions.applyAtLaunch()
    }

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

            // The company page mounts at launch (from last launch's Remote Config values, or as
            // soon as the fetch switches it on), underneath the splash, so it is already loaded
            // and drawn when the splash fades away.
            if let portal = appState.portalModel {
                PortalView(viewModel: portal)
                    // A new address from the fetch replaces the model: start a fresh web view.
                    .id(ObjectIdentifier(portal))
                    .allowsHitTesting(appState.stage == .portal)
                    .accessibilityHidden(appState.stage != .portal)
                    .transition(.opacity)
                    .zIndex(0)
            }

            Group {
                switch appState.stage {
                case .splash:
                    SplashView()
                        .transition(.opacity)
                case .portal:
                    EmptyView()   // shown above, so the web view isn't rebuilt when the splash lifts
                case .onboarding:
                    OnboardingView()
                        .transition(.opacity)
                case .main:
                    MainTabView()
                        .transition(.opacity)
                }
            }
            .zIndex(1)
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
