import Combine
import Foundation

/// Profile tab: identity (with an explicit edit step for name and avatar), career stats,
/// game-feel settings and Delete My Data.
@MainActor
final class ProfileViewModel: ObservableObject {
    struct AlertContent: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    struct SyncStatus {
        let title: String
        let detail: String
        let icon: String
        let isGood: Bool
    }

    // Edit sheet
    @Published var isEditing = false
    @Published var draftName = ""
    @Published var draftAvatar = 0

    @Published var isConfirmingDelete = false
    @Published private(set) var isDeleting = false
    @Published var alert: AlertContent?

    private let profileStore: ProfileStore
    private let firebase: FirebaseService
    private let settings: AppSettings
    private var cancellables = Set<AnyCancellable>()

    init() {
        profileStore = .shared
        firebase = .shared
        settings = .shared
        profileStore.objectWillChange
            .merge(with: firebase.objectWillChange, settings.objectWillChange)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    // MARK: Read-only state

    var profile: PlayerProfile { profileStore.profile }
    var stats: PlayerStats { profileStore.profile.stats }
    var winRateText: String { "\(Int((stats.winRate * 100).rounded()))%" }
    var favouriteNumberText: String { stats.favouriteNumber.map(String.init) ?? "–" }

    var memberSince: String {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MMMMyyyy")
        return "Playing since \(formatter.string(from: Date(timeIntervalSince1970: profile.createdAt)))"
    }

    var syncStatus: SyncStatus {
        switch firebase.syncState {
        case .synced:
            return SyncStatus(title: "Backed up", detail: "Your stats are saved to your online account.", icon: "checkmark.icloud.fill", isGood: true)
        case .syncing where firebase.isConnected, .localOnly where firebase.isConnected:
            // .localOnly while connected: signed in moments ago (e.g. after Delete My Data), first backup on its way.
            return SyncStatus(title: "Backing up…", detail: "Saving your latest stats online.", icon: "arrow.clockwise.icloud.fill", isGood: true)
        case .syncing, .localOnly:
            return SyncStatus(title: "Saved on this phone", detail: "Your stats will back up when you're online again.", icon: "icloud.slash.fill", isGood: false)
        case .failed:
            return SyncStatus(title: "Saved on this phone", detail: "Online backup isn't available right now. Your stats are safe on this device.", icon: "iphone", isGood: false)
        }
    }

    var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    // MARK: Edit profile

    static var avatarCount: Int { PlayerProfile.avatarCount }

    func beginEditing() {
        draftName = profile.displayName
        draftAvatar = profile.avatarId
        isEditing = true
    }

    /// Shown under the name field while the draft can't be saved.
    var nameProblem: String? {
        let cleaned = ProfileStore.sanitizedName(draftName)
        if cleaned.count < ProfileStore.nameLength.lowerBound { return "Use at least 3 letters or numbers." }
        if cleaned.count > ProfileStore.nameLength.upperBound { return "Keep it to 16 characters or fewer." }
        return nil
    }

    var hasEdits: Bool {
        ProfileStore.sanitizedName(draftName) != profile.displayName || draftAvatar != profile.avatarId
    }

    var canSaveEdits: Bool { nameProblem == nil && hasEdits }

    func selectDraftAvatar(_ id: Int) {
        draftAvatar = id
    }

    func saveEdits() {
        guard canSaveEdits else { return }
        profileStore.update(displayName: draftName, avatarId: draftAvatar)
        isEditing = false
    }

    // MARK: Settings

    var hapticsEnabled: Bool {
        get { settings.hapticsEnabled }
        set { settings.hapticsEnabled = newValue }
    }

    var soundEnabled: Bool {
        get { settings.soundEnabled }
        set { settings.soundEnabled = newValue }
    }

    var soloShotClock: Bool {
        get { settings.aiShotClock }
        set { settings.aiShotClock = newValue }
    }

    // MARK: Delete My Data

    /// Deletes everything, then calls `onDeleted` (which goes straight back to onboarding).
    /// Only a failure shows an alert.
    func deleteData(onDeleted: @escaping @MainActor () -> Void) {
        guard !isDeleting else { return }
        isDeleting = true
        Task {
            do {
                try await firebase.deleteAccountAndData()
                AppSettings.shared.resetForFreshStart()
                onDeleted()
            } catch {
                alert = AlertContent(title: "Couldn't delete your data", message: error.localizedDescription)
            }
            isDeleting = false
        }
    }
}
