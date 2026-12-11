import Foundation

/// Pre-match lobby screen: quick-match search, hosting a friends room, or joining one by code.
/// Firebase I/O lives in `MatchmakingService`; this class owns the screen's state machine,
/// the search clock and the user-facing wording.
@MainActor
final class OnlineLobbyViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case searching
        case creatingRoom
        case hosting(code: String)
        case joining(code: String)
        case matched(OnlineMatchInfo)
        /// Nobody else was searching, so a stand-in player takes the other side.
        case standIn(StandInOpponent)
        case failed(Failure)
    }

    /// Why the lobby stopped, worded for players. `kind` lets the screen show the right picture:
    /// a dropped connection, a server that refused us, and a wrong room code are different problems.
    struct Failure: Equatable {
        enum Kind: Equatable {
            case offline     // no internet / can't reach the server
            case server      // reached the server, but it said no
            case room        // the code or room itself is the problem
        }

        var kind: Kind
        var title: String
        var message: String

        static let stillConnecting = Failure(
            kind: .offline, title: "Still connecting",
            message: "We haven't reached the game server yet. Check your internet connection and try again."
        )
    }

    /// Seconds of fruitless searching before a stand-in player takes the match. Randomised so
    /// it feels like someone turning up, and short enough that nobody is left waiting.
    static let standInAfter = 9...14
    /// Queue heartbeat, well inside `MatchmakingService.staleQueueMs`.
    private static let heartbeatEvery = 15

    @Published private(set) var state: State = .idle
    @Published private(set) var elapsed = 0

    let flow: OnlineFlow
    private let firebase: FirebaseService
    private let profileStore: ProfileStore
    private var matchmaking: MatchmakingService?
    private var ticker: Timer?
    private var standInAt = OnlineLobbyViewModel.standInAfter.upperBound

    init(flow: OnlineFlow) {
        self.flow = flow
        self.firebase = .shared
        self.profileStore = .shared
    }

    var isMatched: Bool {
        switch state {
        case .matched, .standIn: return true
        default: return false
        }
    }

    var elapsedText: String { String(format: "%02d:%02d", elapsed / 60, elapsed % 60) }

    var myAvatar: Int { profileStore.profile.avatarId }


    // MARK: Intents

    func start() {
        stopActivity()
        elapsed = 0
        guard firebase.isReady, let uid = firebase.uid else {
            if case let .failed(message) = firebase.authState {
                state = .failed(Self.signInFailure(message))
            } else {
                state = .failed(.stillConnecting)
            }
            firebase.retry()
            return
        }
        // A previous refusal may be fixed by now; re-arm the presence listeners while we try.
        if firebase.serverRefused { firebase.retry() }

        let profile = profileStore.profile
        let me = LobbyPlayer(uid: uid, name: profile.displayName, avatar: profile.avatarId)
        let service = MatchmakingService(root: firebase.root)
        matchmaking = service
        let completion: MatchmakingService.Completion = { [weak self] result in
            switch result {
            case let .success(info): self?.matched(info)
            case let .failure(error): self?.fail(Self.failure(for: error))
            }
        }

        switch flow {
        case .quickMatch:
            state = .searching
            standInAt = Int.random(in: Self.standInAfter)
            startTicker()
            service.findQuickMatch(me: me, nowMs: firebase.serverNowMs, completion: completion)
        case let .hostRoom(format):
            state = .creatingRoom
            startTicker()
            service.hostRoom(me: me, format: format, onCodeReady: { [weak self] code in
                self?.state = .hosting(code: code)
            }, completion: completion)
        case let .joinRoom(rawCode):
            let code = rawCode.filter(\.isNumber)
            guard code.count == 6 else {
                fail(Failure(kind: .room, title: "Check the code", message: "Room codes are 6 digits."))
                return
            }
            state = .joining(code: code)
            startTicker()
            service.joinRoom(code: code, me: me, completion: completion)
        }
    }

    /// Called when the user backs out before a match starts.
    func cancel() {
        guard !isMatched else { return }
        stopActivity()
        state = .idle
    }

    // MARK: Internals

    private func stopActivity() {
        matchmaking?.cancel()
        matchmaking = nil
        ticker?.invalidate()
        ticker = nil
    }

    private func startTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        elapsed += 1
        guard case .searching = state else { return }
        if elapsed >= standInAt {
            startStandInMatch()
        } else if elapsed % Self.heartbeatEvery == 0 {
            matchmaking?.refreshQueueEntry(nowMs: firebase.serverNowMs)
        }
    }

    /// Leaves the queue and pairs the player with a stand-in instead.
    private func startStandInMatch() {
        stopActivity()
        state = .standIn(Self.makeStandIn(avoiding: profileStore.profile.displayName))
        Haptics.shared.impact(.heavy)
    }

    /// Names that read like other players' tags: a mix of the app's default names and custom ones.
    nonisolated private static let standInNames = [
        "Aarav_18", "Kabir07", "Rohan_45", "Zara_11", "Meera99", "Arjun_23", "Ishaan_X", "Dev_Hits6",
        "Sam_Bowls", "Ali_77", "JayYorker", "Neha_08", "Vikram_31", "Tara_K", "Omar_10", "Riya_22",
        "Kunal_Six", "Anaya_5", "Leo_Spin", "Sara_04", "Yash_Blitz", "Nikhil_88", "Mia_Bats", "Zaid_12",
    ]

    nonisolated static func makeStandIn(avoiding ownName: String) -> StandInOpponent {
        var name = ownName
        while name == ownName {
            name = Bool.random() ? (standInNames.randomElement() ?? "Rohan_45") : PlayerProfile.generatedName()
        }
        // Mostly a fair game; sometimes an easy one, sometimes a tough one.
        let roll = Double.random(in: 0...1)
        let difficulty: AIDifficulty = roll < 0.25 ? .rookie : (roll < 0.8 ? .pro : .legend)
        return StandInOpponent(name: name, avatar: Int.random(in: 0..<PlayerProfile.avatarCount), difficulty: difficulty)
    }

    private func matched(_ info: OnlineMatchInfo) {
        ticker?.invalidate()
        ticker = nil
        state = .matched(info)
        Haptics.shared.impact(.heavy)
    }

    private func fail(_ failure: Failure) {
        stopActivity()
        state = .failed(failure)
    }

    nonisolated static func failure(for error: MatchmakingError) -> Failure {
        switch error {
        case let .queueUnavailable(reason):
            return connectionFailure("We couldn't start matchmaking.", reason)
        case let .queueLost(reason):
            return connectionFailure("We lost our place in the queue.", reason)
        case let .roomCreationFailed(reason):
            return connectionFailure("We couldn't create your room.", reason)
        case let .roomLost(reason):
            return connectionFailure("The room closed unexpectedly.", reason)
        case let .roomUnreachable(code, reason):
            return connectionFailure("We couldn't reach room \(code).", reason)
        case let .joinFailed(reason):
            return connectionFailure("We couldn't join the room.", reason)
        case let .roomNotFound(code):
            return Failure(kind: .room, title: "Room not found",
                           message: "There's no room with the code \(code). Check the code with your friend.")
        case .ownRoom:
            return Failure(kind: .room, title: "That's your room",
                           message: "That's your own room code. Share it with a friend instead.")
        case let .roomFull(code):
            return Failure(kind: .room, title: "Room is full", message: "Room \(code) already has two players.")
        case .matchFinished:
            return Failure(kind: .room, title: "Match is over", message: "That match has already finished.")
        case .matchStarted:
            return Failure(kind: .room, title: "Already started", message: "That match has already started.")
        case .roomGone:
            return Failure(kind: .room, title: "Room closed", message: "That room is no longer available.")
        }
    }

    /// Turns a raw Firebase reason into something a player can act on. A refusal from the server
    /// is not an internet problem, so it must not look like one.
    nonisolated static func connectionFailure(_ lead: String, _ reason: String) -> Failure {
        let lower = reason.lowercased()
        if lower.contains("permission") {
            return Failure(kind: .server, title: "Online play unavailable",
                           message: "\(lead) Your internet is fine, but the game server turned the request away. Try again in a little while, or play Solo for now.")
        }
        if lower.contains("network") || lower.contains("offline") || lower.contains("disconnect") || lower.contains("internet") {
            return Failure(kind: .offline, title: "You're offline",
                           message: "\(lead) Check your internet connection and try again.")
        }
        return Failure(kind: .server, title: "Something went wrong", message: "\(lead) \(reason)")
    }

    /// Sign-in failures arrive already worded by `FirebaseService.describe`.
    nonisolated static func signInFailure(_ message: String) -> Failure {
        let lower = message.lowercased()
        if lower.contains("internet") || lower.contains("network") {
            return Failure(kind: .offline, title: "You're offline", message: message)
        }
        return Failure(kind: .server, title: "Online play unavailable", message: message)
    }
}
