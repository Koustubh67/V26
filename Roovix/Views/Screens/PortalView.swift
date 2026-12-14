import SwiftUI
import UIKit
import WebKit

/// Company page from Remote Config, shown after the splash. A system navigation bar carries the
/// title and a Continue button into the game; a Safari-style toolbar at the bottom has
/// back / forward / home / reload.
/// `AppState` owns the view model, so the page can start loading underneath the splash.
struct PortalView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var viewModel: PortalViewModel

    var body: some View {
        NavigationStack {
            content
                .overlay(alignment: .top) { progressBar }
                .background(Theme.background.ignoresSafeArea())
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbarContent }
                .toolbarBackground(Theme.surface, for: .navigationBar, .bottomBar)
                .toolbarBackground(.visible, for: .navigationBar, .bottomBar)
                .toolbarColorScheme(.dark, for: .navigationBar, .bottomBar)
        }
    }

    // MARK: Bars

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            titleView
        }
        ToolbarItem(placement: .navigationBarTrailing) {
            Button {
                Haptics.shared.impact(.medium)
                appState.finishPortal()
            } label: {
                Text("Continue")
                    .font(.ui(16, .bold))
                    .foregroundColor(Theme.accent)
            }
            .accessibilityIdentifier("portal.continue")
        }
        ToolbarItemGroup(placement: .bottomBar) {
            toolbarButton("chevron.left", "Back", enabled: viewModel.canGoBack, action: viewModel.goBack)
            Spacer()
            toolbarButton("chevron.right", "Forward", enabled: viewModel.canGoForward, action: viewModel.goForward)
            Spacer()
            toolbarButton("house", "Home", action: viewModel.goHome)
            Spacer()
            toolbarButton("arrow.clockwise", "Reload", action: viewModel.reload)
        }
    }

    /// Page title, with the padlock and current domain underneath (or beside it, when the title
    /// already is the domain).
    private var titleView: some View {
        VStack(spacing: 1) {
            HStack(spacing: 5) {
                if viewModel.hostSubtitle == nil { lockIcon }
                Text(viewModel.title)
                    .font(.ui(16, .bold))
                    .foregroundColor(Theme.textPrimary)
            }
            if let host = viewModel.hostSubtitle {
                HStack(spacing: 3) {
                    lockIcon
                    Text(host)
                        .font(.ui(11, .semibold))
                        .foregroundColor(Theme.textTertiary)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
    }

    private var lockIcon: some View {
        Image(systemName: "lock.fill")
            .font(.system(size: 9, weight: .bold))
            .foregroundColor(Theme.textTertiary)
    }

    private func toolbarButton(_ icon: String, _ label: String, enabled: Bool = true,
                               action: @escaping () -> Void) -> some View {
        Button {
            Haptics.shared.tap()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(enabled ? Theme.textPrimary : Theme.textTertiary.opacity(0.5))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.88))
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    /// Thin lime bar under the navigation bar while a page loads.
    private var progressBar: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(Theme.accent)
                .frame(width: proxy.size.width * max(0.06, viewModel.progress))
                .animation(.easeOut(duration: 0.25), value: viewModel.progress)
        }
        .frame(height: 2)
        .opacity(viewModel.isLoading ? 1 : 0)
        .animation(.easeInOut(duration: 0.3), value: viewModel.isLoading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Page

    private var content: some View {
        ZStack {
            PortalWebViewRepresentable(viewModel: viewModel)

            if let message = viewModel.errorMessage {
                errorState(message)
                    .transition(.opacity)
            } else if !viewModel.hasContent {
                loadingState
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: viewModel.errorMessage)
        .animation(.easeInOut(duration: 0.25), value: viewModel.hasContent)
    }

    private var loadingState: some View {
        VStack(spacing: 14) {
            ProgressView()
                .tint(Theme.accent)
                .scaleEffect(1.2)
            Text("Loading…")
                .font(.ui(14, .semibold))
                .foregroundColor(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 18) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 30, weight: .bold))
                .foregroundColor(Theme.accent)
                .frame(width: 72, height: 72)
                .background(Circle().fill(Theme.accent.opacity(0.12)))

            VStack(spacing: 8) {
                Text("Unable to load the page")
                    .font(.display(20, .bold))
                    .foregroundColor(Theme.textPrimary)
                Text(message)
                    .font(.ui(15))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                Haptics.shared.tap()
                viewModel.reload()
            } label: {
                Label("Try again", systemImage: "arrow.clockwise")
            }
            .buttonStyle(SecondaryButtonStyle(height: 48))
            .frame(maxWidth: 200)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }

}

// MARK: - UIViewRepresentable bridge

private struct PortalWebViewRepresentable: UIViewRepresentable {
    let viewModel: PortalViewModel

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        // Transparent until the page paints, so the app's night background shows instead of white.
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear

        context.coordinator.observe(webView)
        viewModel.webView = webView
        webView.load(viewModel.homeRequest)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.stopObserving()
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let viewModel: PortalViewModel
        private var observations: [NSKeyValueObservation] = []

        init(viewModel: PortalViewModel) {
            self.viewModel = viewModel
        }

        /// KVO catches what delegate callbacks miss: load progress, and back/forward changes made
        /// by single-page sites that never trigger a full navigation.
        func observe(_ webView: WKWebView) {
            let viewModel = self.viewModel
            observations = [
                webView.observe(\.estimatedProgress, options: [.new]) { webView, _ in
                    DispatchQueue.main.async { viewModel.updateProgress(webView.estimatedProgress) }
                },
                webView.observe(\.canGoBack, options: [.new]) { webView, _ in
                    DispatchQueue.main.async { viewModel.syncNavigationState(from: webView) }
                },
                webView.observe(\.canGoForward, options: [.new]) { webView, _ in
                    DispatchQueue.main.async { viewModel.syncNavigationState(from: webView) }
                },
                webView.observe(\.url, options: [.new]) { webView, _ in
                    DispatchQueue.main.async { viewModel.syncNavigationState(from: webView) }
                },
            ]
        }

        func stopObserving() {
            observations.forEach { $0.invalidate() }
            observations = []
        }

        // MARK: Navigation policy

        /// Your own domain stays in the app over `https`; everything else (other sites, `tel:`,
        /// `mailto:`, App Store links) opens outside the app.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .cancel }

            let scheme = url.scheme?.lowercased() ?? ""
            if scheme == "about" || scheme == "blob" || scheme == "data" {
                return .allow
            }

            // Embedded frames (videos, maps, widgets) may load from other web domains.
            if !(navigationAction.targetFrame?.isMainFrame ?? true) {
                return (scheme == "https" || scheme == "http") ? .allow : .cancel
            }

            if scheme == "https", viewModel.isAllowedDomain(url) {
                return .allow
            }

            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            return .cancel
        }

        /// `target="_blank"` links and `window.open`: same rule, but load in this web view.
        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            guard navigationAction.targetFrame == nil, let url = navigationAction.request.url else {
                return nil
            }
            if url.scheme?.lowercased() == "https", viewModel.isAllowedDomain(url) {
                webView.load(navigationAction.request)
            } else {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
            return nil
        }

        // MARK: Navigation progress

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            viewModel.syncNavigationState(from: webView)
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            viewModel.didCommit(in: webView)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            viewModel.didFinish(in: webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            viewModel.handleFailure(error, in: webView)
        }

        func webView(_ webView: WKWebView,
                     didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            viewModel.handleFailure(error, in: webView)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.reload()
        }
    }
}

#if DEBUG
struct PortalView_Previews: PreviewProvider {
    static var previews: some View {
        PortalView(viewModel: PortalViewModel(config: PortalConfig(url: URL(string: "https://www.apple.com")!,
                                                                   title: "Portal", allowedHost: nil)))
            .environmentObject(AppState())
            .preferredColorScheme(.dark)
    }
}
#endif