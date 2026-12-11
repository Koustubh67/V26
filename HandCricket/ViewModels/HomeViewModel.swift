import Combine
import Foundation

/// Play tab: greeting, live connection badge, form guide and recent matches.
@MainActor
final class HomeViewModel: ObservableObject {
    enum Connection: Equatable {
        case online(players: Int)
        case connecting
        case offline
        /// Connected to the internet, but the game server refused access.
        case unavailable
    }

    /// Recent match whose full scorecard is open.
    @Published var selectedMatch: MatchSummary?

    private let profileStore: ProfileStore
    private let firebase: FirebaseService
    private var cancellables = Set<AnyCancellable>()

    init() {
        profileStore = .shared
        firebase = .shared
        // Re-render whenever any underlying store changes.
        profileStore.objectWillChange
            .merge(with: firebase.objectWillChange)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    var profile: PlayerProfile { profileStore.profile }
    var stats: PlayerStats { profileStore.profile.stats }
    var winRateText: String { "\(Int((stats.winRate * 100).rounded()))%" }
    var recentMatches: [MatchSummary] { Array(profileStore.recentMatches.prefix(3)) }

    /// Last five counted results, oldest first (so the newest sits on the right).
    var form: [MatchSummary.Outcome] {
        Array(profileStore.recentMatches.filter { $0.resolvedKind.countsTowardStats }.prefix(5).map(\.outcome).reversed())
    }

    var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    var streakText: String? {
        stats.winStreak >= 2 ? "\(stats.winStreak) wins in a row" : nil
    }

    var connection: Connection {
        if case .failed = firebase.authState { return .offline }
        if firebase.serverRefused { return .unavailable }
        if firebase.isReady && firebase.isConnected { return .online(players: max(1, firebase.onlineCount)) }
        return .connecting
    }

    /// Why online play is unavailable, if it is.
    var connectionError: String? {
        if case let .failed(message) = firebase.authState { return message }
        if firebase.serverRefused {
            return "The game server isn't letting us in right now. Solo and Pass & Play still work."
        }
        return nil
    }

    func retryConnection() {
        firebase.retry()
    }
}
