import SwiftUI
import UIKit
import WebKit

/// Company page from Remote Config, shown after the splash. Full screen: no top bar and no
/// status bar, and the page's own background fills the strip at the top. A Safari-style toolbar
/// at the bottom has back / forward / home / reload.
/// `AppState` owns the view model, so the page can start loading underneath the splash.
struct PortalView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var viewModel: PortalViewModel

    var body: some View {
        NavigationStack {
            content
                .overlay(alignment: .top) { progressBar }
                .background(pageColor.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
                .toolbar { toolbarContent }
                .toolbarBackground(Theme.surface, for: .bottomBar)
                .toolbarBackground(.visible, for: .bottomBar)
                .toolbarColorScheme(.dark, for: .bottomBar)
        }
        // Only once the splash has lifted: the page is mounted underneath it while it loads.
        .statusBarHidden(appState.stage == .portal)
    }

    /// The page's background once it has loaded, so the strip above it matches; navy before that.
    private var pageColor: Color {
        viewModel.pageBackground.map { Color(uiColor: $0) } ?? Theme.background
    }

    // MARK: Bars

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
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

    /// Thin yellow bar along the top of the safe area while a page loads.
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
                .ignoresSafeArea(edges: .top)

            // Errors never show here: 4xx pages render, and unrecoverable ones close the page.
            if !viewModel.hasContent {
                loadingState
                    .transition(.opacity)
            }
        }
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
        // Reports when each page has drawn its content, so the splash can lift without waiting
        // for every web font and image.
        config.userContentController.addUserScript(WKUserScript(source: PortalViewModel.contentReadyScript,
                                                                injectionTime: .atDocumentEnd,
                                                                forMainFrameOnly: true))
        config.userContentController.add(context.coordinator, name: PortalViewModel.contentReadyMessage)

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
        // The content controller holds its message handler strongly; let the coordinator go.
        webView.configuration.userContentController.removeScriptMessageHandler(forName: PortalViewModel.contentReadyMessage)
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        private let viewModel: PortalViewModel
        private var observations: [NSKeyValueObservation] = []
        /// A main-page load has started but not yet committed. A new main-frame request the page
        /// makes in this window (not a tap) is a redirect: HTTP 3xx, or the page sending itself on.
        private var mainFrameLoadPending = false

        init(viewModel: PortalViewModel) {
            self.viewModel = viewModel
        }

        /// `PortalViewModel.contentReadyScript`: the page has drawn its content.
        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard message.name == PortalViewModel.contentReadyMessage else { return }
            viewModel.didDrawContent(topColorCSS: message.body as? String ?? "")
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

        /// Your own domain stays in the app over `https`, and redirects are followed in the app
        /// wherever they lead. Everything else (other sites, `tel:`, `mailto:`, App Store links)
        /// opens outside the app.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .cancel }

            let scheme = url.scheme?.lowercased() ?? ""
            let isWeb = scheme == "https" || scheme == "http"
            if scheme == "about" || scheme == "blob" || scheme == "data" {
                return .allow
            }

            // Embedded frames (videos, maps, widgets) may load from other web domains.
            if !(navigationAction.targetFrame?.isMainFrame ?? true) {
                return isWeb ? .allow : .cancel
            }

            // HTTP 3xx: keep the page open and follow the redirect, even to another domain.
            if mainFrameLoadPending, navigationAction.navigationType == .other, isWeb {
                viewModel.didRedirect(to: url)
                return .allow
            }

            if scheme == "https", viewModel.isAllowedDomain(url) {
                return .allow
            }

            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            return .cancel
        }

        /// The main page's HTTP status: 2xx and 4xx are shown (3xx never gets here, it is
        /// followed). 5xx is unrecoverable, so the page closes and the app carries on.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
            if navigationResponse.isForMainFrame,
               let status = (navigationResponse.response as? HTTPURLResponse)?.statusCode,
               status >= 500 {
                viewModel.didReceiveServerError(statusCode: status)
                return .cancel
            }
            return .allow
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
            mainFrameLoadPending = true
            viewModel.syncNavigationState(from: webView)
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            mainFrameLoadPending = false
            viewModel.didCommit(in: webView)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            mainFrameLoadPending = false
            viewModel.didFinish(in: webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            mainFrameLoadPending = false
            viewModel.handleFailure(error, in: webView)
        }

        func webView(_ webView: WKWebView,
                     didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            mainFrameLoadPending = false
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