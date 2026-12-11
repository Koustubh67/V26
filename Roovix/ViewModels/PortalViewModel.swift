import Foundation
import WebKit

/// Company page shown after the splash: page loading state, navigation controls and which
/// links stay inside the app.
@MainActor
final class PortalViewModel: ObservableObject {
    let url: URL
    let title: String
    let allowedHost: String

    @Published private(set) var isLoading = false
    @Published private(set) var progress: Double = 0
    /// Something has been drawn at least once, so the first-load spinner can go.
    @Published private(set) var hasContent = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var currentHost: String?
    @Published private(set) var errorMessage: String?

    /// Set by the web view bridge. Weak: SwiftUI owns the web view.
    weak var webView: WKWebView?

    /// The first page has finished loading or failed, so the splash in front of it can lift.
    private var firstLoadEnded = false
    private var firstLoadWaiter: CheckedContinuation<Void, Never>?

    init(config: PortalConfig) {
        url = config.url
        title = config.title
        allowedHost = (config.allowedHost ?? config.url.host ?? "").lowercased()
        currentHost = config.url.host
    }

    var homeRequest: URLRequest { URLRequest(url: url) }

    /// Domain shown under the title, or `nil` when the title already is that domain.
    var hostSubtitle: String? {
        guard let host = currentHost, host.caseInsensitiveCompare(title) != .orderedSame else { return nil }
        return host
    }

    /// `example.com`, `www.example.com` and any `*.example.com` subdomain stay in the app.
    func isAllowedDomain(_ targetURL: URL) -> Bool {
        guard let host = targetURL.host?.lowercased(), !allowedHost.isEmpty else { return false }
        let rootDomain = allowedHost.hasPrefix("www.") ? String(allowedHost.dropFirst(4)) : allowedHost
        return host == rootDomain || host.hasSuffix("." + rootDomain)
    }

    // MARK: Navigation controls

    func goBack() {
        webView?.goBack()
    }

    func goForward() {
        webView?.goForward()
    }

    func goHome() {
        errorMessage = nil
        webView?.load(homeRequest)
    }

    func reload() {
        errorMessage = nil
        if webView?.url == nil {
            goHome()
        } else {
            webView?.reload()
        }
    }

    // MARK: Web view state sync

    func syncNavigationState(from webView: WKWebView) {
        isLoading = webView.isLoading
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        if let host = webView.url?.host { currentHost = host }
        if webView.isLoading { errorMessage = nil }
    }

    func updateProgress(_ value: Double) {
        progress = value
    }

    func didCommit(in webView: WKWebView) {
        hasContent = true
        syncNavigationState(from: webView)
    }

    func didFinish(in webView: WKWebView) {
        syncNavigationState(from: webView)
        endFirstLoad()
    }

    func handleFailure(_ error: Error, in webView: WKWebView) {
        syncNavigationState(from: webView)
        isLoading = false
        let nsError = error as NSError
        // A cancelled load is usually replaced by another (a redirect), which ends the wait itself.
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        // "Frame load interrupted": we cancelled the load on purpose (e.g. it opened in Safari).
        if nsError.domain == "WebKitErrorDomain" && nsError.code == 102 { return }
        errorMessage = Self.message(for: nsError)
        endFirstLoad()
    }

    // MARK: Launch

    /// Returns once the first page has finished loading or failed, or after `timeout` seconds,
    /// whichever comes first. The splash stays up until then.
    func waitForFirstLoad(timeout: TimeInterval) async {
        guard !firstLoadEnded, timeout > 0 else { return }
        await withCheckedContinuation { continuation in
            firstLoadWaiter = continuation
            Task {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                self.endFirstLoad()
            }
        }
    }

    private func endFirstLoad() {
        firstLoadEnded = true
        firstLoadWaiter?.resume()
        firstLoadWaiter = nil
    }

    private static func message(for error: NSError) -> String {
        guard error.domain == NSURLErrorDomain else { return error.localizedDescription }
        switch error.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed:
            return "You're offline. Check your connection and try again."
        case NSURLErrorTimedOut:
            return "The page took too long to respond. Try again in a moment."
        case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed:
            return "We couldn't reach the page right now."
        default:
            return error.localizedDescription
        }
    }
}
