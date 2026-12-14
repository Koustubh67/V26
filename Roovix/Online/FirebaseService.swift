import Foundation
import FirebaseAuth
import FirebaseCore
import FirebaseDatabase

/// Owns Firebase setup: anonymous auth, presence, server clock and the user profile mirror.
/// Only Firebase Auth + Realtime Database are used — no Cloud Functions / Firestore.
@MainActor
final class FirebaseService: ObservableObject {
    static let shared = FirebaseService()

    /// Used only if GoogleService-Info.plist has no DATABASE_URL.
    static let fallbackDatabaseURL = "https://roovix-bebe0-default-rtdb.firebaseio.com"

    enum AuthState: Equatable {
        case idle
        case signingIn
        case signedIn
        case failed(String)
    }

    /// Whether the local profile has reached `users/{uid}`.
    enum SyncState: Equatable {
        case localOnly
        case syncing
        case synced
        case failed
    }

    @Published private(set) var authState: AuthState = .idle
    @Published private(set) var uid: String?
    @Published private(set) var syncState: SyncState = .localOnly
    @Published private(set) var isConnected = false
    @Published private(set) var onlineCount = 0
    /// The internet is fine but the database refused us (e.g. its security rules block access).
    /// Lets the UI say "online unavailable" instead of pretending we're online or offline.
    @Published private(set) var serverRefused = false

    private(set) var serverTimeOffsetMs: Double = 0
    private var started = false
    private var onlineCountHandle: DatabaseHandle?

    var isReady: Bool { authState == .signedIn && uid != nil }
    var serverNowMs: Double { Date().timeIntervalSince1970 * 1000 + serverTimeOffsetMs }

    private(set) lazy var root: DatabaseReference = {
        let url = FirebaseApp.app()?.options.databaseURL ?? Self.fallbackDatabaseURL
        let database = Database.database(url: url)
        #if DEBUG
        // Debug-only: `-rtdbEmulatorHost 127.0.0.1` points the app at the local RTDB emulator
        // (used by the online UI tests so they never touch production data).
        if let host = UserDefaults.standard.string(forKey: "rtdbEmulatorHost"), !host.isEmpty {
            database.useEmulator(withHost: host, port: 9000)
        }
        #endif
        return database.reference()
    }()

    static func configure() {
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        // Debug `-resetData`: a fresh install also means a new anonymous player.
        if LaunchOptions.resetData { try? Auth.auth().signOut() }
    }

    // MARK: Startup

    func start() {
        guard !started else { return }
        started = true

        root.child(".info/connected").observe(.value) { [weak self] snapshot in
            guard let self else { return }
            self.isConnected = (snapshot.value as? Bool) ?? false
            if self.isConnected { self.registerPresence() }
        }
        root.child(".info/serverTimeOffset").observe(.value) { [weak self] snapshot in
            self?.serverTimeOffsetMs = (snapshot.value as? Double) ?? 0
        }

        if let user = Auth.auth().currentUser {
            handleSignedIn(user)
        } else {
            signInAnonymously()
        }
    }

    /// Returns once anonymous sign-in has finished (signed in or failed), or after `timeout`
    /// seconds, whichever comes first. A returning player is already signed in, so this is instant.
    func waitForSignIn(timeout: TimeInterval) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            switch authState {
            case .signedIn, .failed: return
            case .idle, .signingIn: try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    func signInAnonymously() {
        authState = .signingIn
        Auth.auth().signInAnonymously { [weak self] result, error in
            guard let self else { return }
            if let user = result?.user {
                self.handleSignedIn(user)
            } else {
                self.authState = .failed(Self.describe(error))
            }
        }
    }

    func retry() {
        if Auth.auth().currentUser == nil {
            signInAnonymously()
        } else if serverRefused {
            // Access may have been fixed since (e.g. rules deployed). Re-arm the listeners.
            serverRefused = false
            observeOnlineCount()
            registerPresence()
        }
    }

    private func handleSignedIn(_ user: User) {
        uid = user.uid
        authState = .signedIn
        loadRemoteProfile(uid: user.uid)
        registerPresence()
        observeOnlineCount()
    }

    // MARK: Presence

    private func registerPresence() {
        guard let uid, isConnected else { return }
        let ref = root.child("status").child(uid)
        ref.onDisconnectRemoveValue()
        ref.setValue(["online": true, "since": ServerValue.timestamp()])
    }

    private func observeOnlineCount() {
        guard onlineCountHandle == nil else { return }
        onlineCountHandle = root.child("status").observe(.value, with: { [weak self] snapshot in
            self?.onlineCount = Int(snapshot.childrenCount)
            self?.serverRefused = false
        }, withCancel: { [weak self] error in
            // The listener was revoked (e.g. while switching accounts). Allow a fresh one later.
            self?.onlineCountHandle = nil
            if Self.isPermissionDenied(error) { self?.serverRefused = true }
        })
    }

    // MARK: Profile mirror (users/{uid})

    private func loadRemoteProfile(uid: String) {
        root.child("users").child(uid).getData { [weak self] error, snapshot in
            DispatchQueue.main.async {
                guard error == nil else {
                    guard let self, self.uid == uid else { return }
                    self.syncState = .failed
                    if Self.isPermissionDenied(error) { self.serverRefused = true }
                    return
                }
                var remote: PlayerProfile?
                if let value = snapshot?.value, !(value is NSNull),
                   let data = try? JSONSerialization.data(withJSONObject: value) {
                    remote = try? JSONDecoder().decode(PlayerProfile.self, from: data)
                }
                ProfileStore.shared.merge(remote: remote)
            }
        }
    }

    func pushProfile(_ profile: PlayerProfile) {
        guard let uid,
              let data = try? JSONEncoder().encode(profile),
              let object = try? JSONSerialization.jsonObject(with: data) else { return }
        syncState = .syncing
        root.child("users").child(uid).setValue(object) { [weak self] error, _ in
            guard let self, self.uid == uid else { return }
            self.syncState = error == nil ? .synced : .failed
            if Self.isPermissionDenied(error) { self.serverRefused = true }
        }
    }

    // MARK: Delete My Data

    /// "Delete My Data" (App Store Guideline 5.1.1(v)). Removes every record this user owns in one
    /// atomic multi-path write, deletes the anonymous auth user, then starts fresh with a new one.
    /// If the server refuses or can't be reached, nothing is deleted and the error is thrown, so
    /// the UI never claims a deletion that didn't happen.
    func deleteAccountAndData() async throws {
        guard let user = Auth.auth().currentUser else {
            ProfileStore.shared.reset()
            return
        }
        guard isConnected else { throw ServiceError.offline }
        let uid = user.uid

        _ = try? await root.child("status").child(uid).cancelDisconnectOperations()
        do {
            _ = try await root.updateChildValues([
                "users/\(uid)": NSNull(),
                "status/\(uid)": NSNull(),
                "matchmaking_queue/\(uid)": NSNull(),
            ])
        } catch {
            registerPresence()   // put the presence cleanup back; the account is untouched
            throw ServiceError.deleteFailed(Self.describe(error))
        }

        // Anonymous users never need a recent sign-in, so this normally succeeds. If it doesn't,
        // the server data is already gone and signing out leaves nothing behind on this device.
        try? await user.delete()
        try? Auth.auth().signOut()

        self.uid = nil
        syncState = .localOnly
        serverRefused = false
        ProfileStore.shared.reset()
        signInAnonymously()
    }

    // MARK: Errors

    enum ServiceError: LocalizedError {
        case offline
        case deleteFailed(String)

        var errorDescription: String? {
            switch self {
            case .offline:
                return "You're offline. Connect to the internet and try again. Nothing was deleted."
            case let .deleteFailed(reason):
                return "The server didn't accept the request (\(reason)). Nothing was deleted, so you can safely try again."
            }
        }
    }

    static func isPermissionDenied(_ error: Error?) -> Bool {
        guard let error else { return false }
        return error.localizedDescription.localizedCaseInsensitiveContains("permission")
    }

    static func describe(_ error: Error?) -> String {
        guard let error = error as NSError? else { return "Unknown error" }
        switch error.code {
        case AuthErrorCode.operationNotAllowed.rawValue, AuthErrorCode.adminRestrictedOperation.rawValue:
            return "Anonymous sign-in is disabled. Enable it in Firebase Console → Authentication → Sign-in method → Anonymous."
        case AuthErrorCode.networkError.rawValue:
            return "No internet connection. Online modes need a connection."
        default:
            if error.localizedDescription.localizedCaseInsensitiveContains("permission") {
                return "permission denied"
            }
            return error.localizedDescription
        }
    }
}
