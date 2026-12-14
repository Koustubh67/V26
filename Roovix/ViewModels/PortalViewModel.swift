import Foundation
import UIKit
import WebKit

/// Company page shown after the splash: page loading state, navigation controls and which
/// links stay inside the app.
///
/// How the main page's responses are handled:
/// - HTTP 2xx: shown.
/// - HTTP 3xx: the redirect is followed in the web view, even to another domain.
/// - HTTP 4xx (404, 403…): the server's page is shown, so the player can recover with
///   Back, Home or Reload.
/// - HTTP 5xx, and failures to load at all (offline, DNS, TLS, timeout): unrecoverable. The page
///   closes and the app carries on (`onUnrecoverableError`).
/// Errors in embedded frames or a page's images and scripts never close it.
@MainActor
final class PortalViewModel: ObservableObject {
    /// Name of the message the page's injected script sends once its content is drawn.
    static let contentReadyMessage = "contentReady"

    /// Runs in every page the web view loads, once its HTML and styles are laid out (before web
    /// fonts and images finish downloading). Sends the background drawn at the page's top-left
    /// corner: the first element there, or its nearest ancestor, with a solid background, else
    /// white (the browser default).
    static let contentReadyScript = #"""
    requestAnimationFrame(function () {
      var clear = function (c) { return !c || c === 'transparent' || /^rgba\(.*,\s*0\)$/.test(c); };
      var color = 'rgb(255, 255, 255)';
      for (var el = document.elementFromPoint(1, 1); el; el = el.parentElement) {
        var c = getComputedStyle(el).backgroundColor;
        if (!clear(c)) { color = c; break; }
      }
      window.webkit.messageHandlers.contentReady.postMessage(color);
    });
    """#

    let config: PortalConfig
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
    /// The colour along the top edge of the page. Fills the strip above it (behind the Dynamic
    /// Island), so the page looks like it runs to the top of the screen. `nil` until a page has
    /// drawn its content.
    @Published private(set) var pageBackground: UIColor?

    /// Set by the web view bridge. Weak: SwiftUI owns the web view.
    weak var webView: WKWebView?
    /// Set by `AppState`: the main page hit an unrecoverable error, so close it and carry on
    /// into the app. Called once.
    var onUnrecoverableError: (() -> Void)?

    /// The first page has drawn its content or failed, so the splash in front of it can lift.
    private var firstLoadEnded = false
    private var firstLoadWaiter: CheckedContinuation<Void, Never>?
    /// Hosts a redirect led to. They stay in the app like `allowedHost`, so the page you were
    /// sent to (and its links, Back and Reload) keeps working.
    private var redirectedHosts: Set<String> = []
    private var closedAfterError = false

    init(config: PortalConfig) {
        self.config = config
        url = config.url
        title = config.title
        allowedHost = (config.allowedHost ?? config.url.host ?? "").lowercased()
        currentHost = config.url.host
    }

    var homeRequest: URLRequest { URLRequest(url: url) }

    /// `example.com`, `www.example.com` and any `*.example.com` subdomain stay in the app, as do
    /// hosts a redirect led to.
    func isAllowedDomain(_ targetURL: URL) -> Bool {
        guard let host = targetURL.host?.lowercased() else { return false }
        if redirectedHosts.contains(host) { return true }
        guard !allowedHost.isEmpty else { return false }
        let rootDomain = allowedHost.hasPrefix("www.") ? String(allowedHost.dropFirst(4)) : allowedHost
        return host == rootDomain || host.hasSuffix("." + rootDomain)
    }

    /// The page being loaded was redirected to `url` (HTTP 3xx, or the page sending itself on
    /// before it shows); the web view follows it.
    func didRedirect(to url: URL) {
        if let host = url.host?.lowercased() { redirectedHosts.insert(host) }
    }

    // MARK: Navigation controls

    func goBack() {
        webView?.goBack()
    }

    func goForward() {
        webView?.goForward()
    }

    func goHome() {
        webView?.load(homeRequest)
    }

    func reload() {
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
    }

    func updateProgress(_ value: Double) {
        progress = value
    }

    func didCommit(in webView: WKWebView) {
        hasContent = true
        syncNavigationState(from: webView)
    }

    /// From `contentReadyScript`: the page is laid out and drawn, though web fonts and images may
    /// still be on their way. The splash can lift now instead of waiting for every download.
    func didDrawContent(topColorCSS: String) {
        if let color = Self.color(fromCSS: topColorCSS) { pageBackground = color }
        hasContent = true
        endFirstLoad()
    }

    func didFinish(in webView: WKWebView) {
        syncNavigationState(from: webView)
        endFirstLoad()
    }

    /// The main page couldn't load at all (offline, DNS, TLS, timeout…). Unrecoverable, apart from
    /// loads that were only replaced or stopped on purpose.
    func handleFailure(_ error: Error, in webView: WKWebView) {
        syncNavigationState(from: webView)
        isLoading = false
        let nsError = error as NSError
        // Replaced by another load (a redirect, or a new tap), which carries on by itself.
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        // "Frame load interrupted" (102): we stopped the load on purpose, e.g. it opened in
        // Safari or was a 5xx already handled. "Plug-in handled load" (204): media playing.
        if nsError.domain == "WebKitErrorDomain" && (nsError.code == 102 || nsError.code == 204) { return }
        closeAfterUnrecoverableError()
    }

    /// The main page answered with HTTP 5xx: unrecoverable. (2xx, 3xx and 4xx are shown.)
    func didReceiveServerError(statusCode: Int) {
        closeAfterUnrecoverableError()
    }

    private func closeAfterUnrecoverableError() {
        guard !closedAfterError else { return }
        closedAfterError = true
        onUnrecoverableError?()
        endFirstLoad()
    }

    /// `rgb(r, g, b)` / `rgba(r, g, b, a)` from `getComputedStyle`, or `nil`.
    nonisolated static func color(fromCSS css: String) -> UIColor? {
        let values = css.drop { $0 != "(" }.dropFirst().prefix { $0 != ")" }
            .split { $0 == "," || $0 == " " || $0 == "/" }
            .compactMap { Double($0) }
        guard values.count >= 3 else { return nil }
        let alpha = values.count >= 4 ? values[3] : 1
        guard alpha > 0 else { return nil }
        return UIColor(red: values[0] / 255, green: values[1] / 255, blue: values[2] / 255, alpha: alpha)
    }

    // MARK: Launch

    /// Returns once the first page has drawn its content (or finished loading, or failed), or
    /// after `timeout` seconds, whichever comes first. The splash stays up until then.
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
}
