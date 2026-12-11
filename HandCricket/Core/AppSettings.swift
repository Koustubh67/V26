import Foundation

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    @Published var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: Keys.haptics) } }
    @Published var soundEnabled: Bool {
        didSet {
            defaults.set(soundEnabled, forKey: Keys.sound)
            if !soundEnabled { SoundEngine.shared.setCrowd(0) }
        }
    }
    @Published var aiShotClock: Bool { didSet { defaults.set(aiShotClock, forKey: Keys.shotClock) } }
    @Published var hasOnboarded: Bool { didSet { defaults.set(hasOnboarded, forKey: Keys.onboarded) } }

    private enum Keys {
        static let haptics = "settings.haptics"
        static let sound = "settings.sound"
        static let shotClock = "settings.aiShotClock"
        static let onboarded = "settings.hasOnboarded"
    }

    /// After Delete My Data: back to first-run defaults, so the app starts with onboarding.
    func resetForFreshStart() {
        hapticsEnabled = true
        soundEnabled = true
        aiShotClock = true
        hasOnboarded = false
    }

    private init() {
        defaults.register(defaults: [Keys.haptics: true, Keys.sound: true, Keys.shotClock: true, Keys.onboarded: false])
        hapticsEnabled = defaults.bool(forKey: Keys.haptics)
        soundEnabled = defaults.bool(forKey: Keys.sound)
        aiShotClock = defaults.bool(forKey: Keys.shotClock)
        hasOnboarded = defaults.bool(forKey: Keys.onboarded)
    }
}
