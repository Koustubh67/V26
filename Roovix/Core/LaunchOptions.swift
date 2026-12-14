import Foundation

/// Debug-only launch arguments for testing, store screenshots and the app video. The release
/// kit's Debug folder has a scheme for each set. Release builds ignore them all.
///
/// | Argument          | Effect                                                                  |
/// | ----------------- | ----------------------------------------------------------------------- |
/// | `-demoData`       | Loads a demo player: career stats and ten finished matches, every launch |
/// | `-skipOnboarding` | Opens straight on the Play tab                                          |
/// | `-resetData`      | Starts like a fresh install: local data cleared, new anonymous player   |
///
/// Existing Debug-only arguments: `-portalOff YES`, `-portalURL https://…` (company page) and
/// `-rtdbEmulatorHost 127.0.0.1` (local database emulator).
enum LaunchOptions {
    static let demoData = has("-demoData")
    static let skipOnboarding = has("-skipOnboarding")
    static let resetData = has("-resetData")

    private static func has(_ argument: String) -> Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains(argument)
        #else
        return false
        #endif
    }

    /// Runs from `RoovixApp.init`, before any store reads its saved data.
    @MainActor
    static func applyAtLaunch() {
        #if DEBUG
        let defaults = UserDefaults.standard
        if resetData, let domain = Bundle.main.bundleIdentifier {
            defaults.removePersistentDomain(forName: domain)
        }
        if skipOnboarding {
            defaults.set(true, forKey: "settings.hasOnboarded")
        }
        if demoData {
            DemoData.load(into: .shared)
        }
        #endif
    }
}
