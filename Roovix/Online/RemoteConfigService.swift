import Foundation
import FirebaseRemoteConfig

/// The company page shown after the splash, as configured in Firebase Remote Config.
/// Pure value type, so view models and views can use it without importing Firebase.
struct PortalConfig: Equatable {
    let url: URL
    let title: String
    /// Domain the page may navigate within. Links to any other domain open in Safari.
    let allowedHost: String?
}

/// Reads launch settings from Firebase Remote Config.
///
/// Firebase console → Remote Config parameters. A parameter's default value applies to every user
/// in every country. Only `Portal` is required; the others fall back to the values in `setDefaults`.
///
/// | Key                   | Type    | Meaning                                                          |
/// | --------------------- | ------- | ---------------------------------------------------------------- |
/// | `Portal`              | Boolean | Show the company page after the splash                           |
/// | `portal_url`          | String  | `https://` address of the page (optional, see `defaultPortalURL`) |
/// | `portal_title`        | String  | Not shown at the moment (the page has no top bar)                |
/// | `portal_allowed_host` | String  | Domain allowed in-app (optional, defaults to the URL's own)      |
@MainActor
final class RemoteConfigService {
    static let shared = RemoteConfigService()

    /// How long a fetched config is reused before asking Firebase again.
    #if DEBUG
    private static let minimumFetchInterval: TimeInterval = 0
    #else
    private static let minimumFetchInterval: TimeInterval = 15 * 60
    #endif

    /// Used until a `portal_url` parameter is added in the console.
    static let defaultPortalURL = "https://roovix-app.xyz/privacy-gdpr/"

    private enum Key {
        static let portalEnabled = "Portal"
        static let portalURL = "portal_url"
        static let portalTitle = "portal_title"
        static let portalAllowedHost = "portal_allowed_host"
    }

    private lazy var remoteConfig: RemoteConfig = {
        let config = RemoteConfig.remoteConfig()
        let settings = RemoteConfigSettings()
        settings.minimumFetchInterval = Self.minimumFetchInterval
        settings.fetchTimeout = 10
        config.configSettings = settings
        // Off until the console says otherwise, so a failed first fetch never shows a blank page.
        config.setDefaults([
            Key.portalEnabled: false as NSNumber,
            Key.portalURL: Self.defaultPortalURL as NSString,
            Key.portalTitle: "" as NSString,
            Key.portalAllowedHost: "" as NSString,
        ])
        return config
    }()

    private init() {}

    /// The page from the values an earlier launch fetched, readable before this launch's fetch
    /// finishes, so it can start loading straight away. `nil` on a fresh install or when the page
    /// was off.
    func cachedPortal() async -> PortalConfig? {
        if let override = Self.debugOverride() { return override }
        let remoteConfig = self.remoteConfig
        // Saved values are read from disk in the background at startup; wait for them.
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            remoteConfig.ensureInitialized { _ in continuation.resume() }
        }
        guard remoteConfig.lastFetchTime != nil else { return nil }
        return currentPortal()
    }

    /// Debug-only launch arguments: `-portalOff YES` (UI tests) or `-portalURL https://…`.
    /// `nil` means no override; `.some(nil)` means the page is forced off.
    private static func debugOverride() -> PortalConfig?? {
        #if DEBUG
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "portalOff") { return .some(nil) }
        if let preview = defaults.string(forKey: "portalURL") {
            return .some(makePortal(enabled: true, url: preview, title: "", allowedHost: ""))
        }
        #endif
        return nil
    }

    /// Fetches and activates the latest values, then returns the company page to show (or `nil`).
    ///
    /// Waits at most `timeout` seconds when values from an earlier launch are cached (a slow fetch
    /// then applies from the next launch). A fresh install has nothing cached, and its first fetch
    /// also has to register the install with Firebase, so it may wait up to `firstFetchTimeout`.
    func loadPortal(timeout: TimeInterval, firstFetchTimeout: TimeInterval) async -> PortalConfig? {
        if let override = Self.debugOverride() { return override }

        let remoteConfig = self.remoteConfig
        let hasCachedValues = remoteConfig.lastFetchTime != nil
        let wait = hasCachedValues ? timeout : firstFetchTimeout
        let started = Date()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let gate = ResumeOnce(continuation)
            remoteConfig.fetchAndActivate { status, error in
                #if DEBUG
                let seconds = String(format: "%.1f", Date().timeIntervalSince(started))
                print("Remote Config fetch: status \(status.rawValue) after \(seconds)s, error: \(error?.localizedDescription ?? "none")")
                #endif
                gate.resume()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { gate.resume() }
        }
        let portal = currentPortal()
        #if DEBUG
        print("Remote Config: page \(portal?.url.absoluteString ?? "off") (waited up to \(Int(wait))s, cached: \(hasCachedValues))")
        #endif
        return portal
    }

    private func currentPortal() -> PortalConfig? {
        Self.makePortal(
            enabled: remoteConfig[Key.portalEnabled].boolValue,
            url: remoteConfig[Key.portalURL].stringValue,
            title: remoteConfig[Key.portalTitle].stringValue,
            allowedHost: remoteConfig[Key.portalAllowedHost].stringValue
        )
    }

    /// Only a switched-on, well-formed `https` address counts as a page to show.
    nonisolated static func makePortal(enabled: Bool, url: String, title: String, allowedHost: String) -> PortalConfig? {
        guard enabled,
              let url = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty else { return nil }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowedHost = allowedHost.trimmingCharacters(in: .whitespacesAndNewlines)
        return PortalConfig(
            url: url,
            title: title.isEmpty ? host : title,
            allowedHost: allowedHost.isEmpty ? nil : allowedHost
        )
    }
}

/// Resumes a continuation exactly once, whichever of fetch-finished or timeout comes first.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?

    init(_ continuation: CheckedContinuation<Void, Never>) {
        self.continuation = continuation
    }

    func resume() {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume()
    }
}
