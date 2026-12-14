import Foundation

struct PlayerStats: Codable, Equatable {
    var matchesPlayed = 0
    var wins = 0
    var losses = 0
    var ties = 0
    var totalRuns = 0
    var totalWickets = 0
    var highestScore = 0
    var winStreak = 0
    var bestStreak = 0
    /// How often the player threw each number (index 0 = "1").
    var numberCounts: [Int] = Array(repeating: 0, count: 6)

    var winRate: Double { matchesPlayed == 0 ? 0 : Double(wins) / Double(matchesPlayed) }

    var favouriteNumber: Int? {
        guard numberCounts.count == 6, let maxCount = numberCounts.max(), maxCount > 0 else { return nil }
        return (numberCounts.firstIndex(of: maxCount) ?? 0) + 1
    }

    enum CodingKeys: String, CodingKey {
        case matchesPlayed, wins, losses, ties, totalRuns, totalWickets, highestScore, winStreak, bestStreak, numberCounts
    }

    init() {}

    // Tolerant decoding so older / partial records from the database never fail.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        matchesPlayed = try c.decodeIfPresent(Int.self, forKey: .matchesPlayed) ?? 0
        wins = try c.decodeIfPresent(Int.self, forKey: .wins) ?? 0
        losses = try c.decodeIfPresent(Int.self, forKey: .losses) ?? 0
        ties = try c.decodeIfPresent(Int.self, forKey: .ties) ?? 0
        totalRuns = try c.decodeIfPresent(Int.self, forKey: .totalRuns) ?? 0
        totalWickets = try c.decodeIfPresent(Int.self, forKey: .totalWickets) ?? 0
        highestScore = try c.decodeIfPresent(Int.self, forKey: .highestScore) ?? 0
        winStreak = try c.decodeIfPresent(Int.self, forKey: .winStreak) ?? 0
        bestStreak = try c.decodeIfPresent(Int.self, forKey: .bestStreak) ?? 0
        let counts = (try? c.decodeIfPresent([Int].self, forKey: .numberCounts)) ?? nil
        numberCounts = (counts?.count == 6) ? counts! : Array(repeating: 0, count: 6)
    }
}

struct PlayerProfile: Codable, Equatable {
    var displayName: String
    var avatarId: Int
    var createdAt: TimeInterval
    var stats: PlayerStats

    /// Number of avatars to choose from (see `AvatarView`).
    static let avatarCount = 8

    /// A default name like "Yorker_482", used until the player picks their own.
    static func generatedName() -> String {
        let prefixes = ["Striker", "Spinner", "Yorker", "Slogger", "Googly", "Bouncer", "Keeper", "Opener"]
        return "\(prefixes.randomElement()!)_\(Int.random(in: 100...999))"
    }

    static func generated() -> PlayerProfile {
        PlayerProfile(displayName: generatedName(), avatarId: 0, createdAt: Date().timeIntervalSince1970, stats: PlayerStats())
    }
}

/// One innings of a finished match, kept small for history: who batted, the score, and every
/// delivery's label ("6", "4", "W", "•" for a dot, "wd" for a wide).
struct InningsDigest: Codable, Equatable {
    var batter: String
    var isMine: Bool
    var score: String
    var balls: [String]

    init(batter: String, isMine: Bool, score: String, balls: [String]) {
        self.batter = batter
        self.isMine = isMine
        self.score = score
        self.balls = balls
    }

    init(innings: InningsState, batterName: String, isMine: Bool) {
        self.init(batter: batterName, isMine: isMine, score: innings.scoreText,
                  balls: innings.balls.map(\.shortLabel))
    }

    static let wideLabel = "wd"

    /// Deliveries grouped into overs of six legal balls. Wides belong to the over they were
    /// bowled in but don't count toward its six.
    var overs: [[String]] {
        var result: [[String]] = []
        var current: [String] = []
        var legal = 0
        for ball in balls {
            current.append(ball)
            if ball != Self.wideLabel { legal += 1 }
            if legal == 6 {
                result.append(current)
                current = []
                legal = 0
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    var legalBalls: Int { balls.filter { $0 != Self.wideLabel }.count }

    /// Runs from the "21/1" score.
    var runs: Int? { score.split(separator: "/").first.flatMap { Int($0) } }
}

struct MatchSummary: Codable, Identifiable, Equatable {
    enum Outcome: String, Codable { case won, lost, tied }

    var id = UUID()
    var date = Date()
    var opponent: String
    /// Display label written at the time (e.g. "Solo · Legend"). Kept for older records.
    var mode: String
    var outcome: Outcome
    var myScore: String
    var opponentScore: String
    var detail: String
    // Added later — optional so older saved history still decodes.
    var kind: MatchMode?
    var overs: Int?
    var wickets: Int?
    var opponentAvatar: Int?
    /// Ball-by-ball scorecard in batting order. `nil` for matches saved before it was recorded.
    var innings: [InningsDigest]?

    var resolvedKind: MatchMode { kind ?? Self.kind(fromLegacyLabel: mode) }

    var format: MatchFormat? {
        guard let overs, let wickets else { return nil }
        return MatchFormat(overs: overs, wickets: wickets)
    }

    static func kind(fromLegacyLabel label: String) -> MatchMode {
        if label.hasPrefix("Pass") { return .passAndPlay }
        if label.hasPrefix("Friends") { return .friends }
        if label.hasPrefix("Quick") { return .quick }
        return .solo
    }

    /// Older builds called the offline opponents "Legend AI" etc. Rename them in saved history.
    func migrated() -> MatchSummary {
        var copy = self
        if copy.kind == nil { copy.kind = Self.kind(fromLegacyLabel: mode) }
        if copy.opponent.hasSuffix(" AI") { copy.opponent = String(copy.opponent.dropLast(3)) }
        copy.mode = copy.mode.replacingOccurrences(of: "Tactical AI", with: "Solo")
        copy.detail = copy.detail.replacingOccurrences(of: " AI won", with: " won")
        return copy
    }
}

/// Local-first profile. The local copy is the source of truth for the UI and is mirrored to
/// `users/{uid}` in the Realtime Database whenever we're signed in.
@MainActor
final class ProfileStore: ObservableObject {
    static let shared = ProfileStore()

    @Published private(set) var profile: PlayerProfile
    @Published private(set) var recentMatches: [MatchSummary]

    private let defaults = UserDefaults.standard
    private let profileKey = "profile.v1"
    private let historyKey = "history.v1"

    private init() {
        if let data = defaults.data(forKey: profileKey),
           let saved = try? JSONDecoder().decode(PlayerProfile.self, from: data) {
            profile = saved
        } else {
            profile = .generated()
        }
        if let data = defaults.data(forKey: historyKey),
           let saved = try? JSONDecoder().decode([MatchSummary].self, from: data) {
            recentMatches = saved.map { $0.migrated() }
        } else {
            recentMatches = []
        }
        persistLocal()
    }

    // MARK: Editing

    static let nameLength = 3...16

    /// Display names use letters, numbers, "_" and "-"; spaces become underscores.
    static func sanitizedName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "_")
        return String(trimmed.filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" })
    }

    func rename(_ name: String) {
        update(displayName: name, avatarId: profile.avatarId)
    }

    func setAvatar(_ id: Int) {
        update(displayName: profile.displayName, avatarId: id)
    }

    /// Saves a name and avatar together. An invalid name keeps the current one.
    func update(displayName: String, avatarId: Int) {
        let cleaned = Self.sanitizedName(displayName)
        if Self.nameLength.contains(cleaned.count) { profile.displayName = cleaned }
        profile.avatarId = avatarId
        save()
    }

    // MARK: Match recording

    static let historyLimit = 50

    /// Records a finished match for the local player. Pass & Play never counts toward stats.
    /// `selfName` is the local side's name, used in Pass & Play where "You" would be ambiguous.
    func record(state: MatchState, localSide: PlayerSide, selfName: String, opponent: String,
                opponentAvatar: Int?, kind: MatchMode, label: String) {
        let countsTowardStats = kind.countsTowardStats
        guard let result = state.result else { return }

        let outcome: MatchSummary.Outcome
        switch result.winner {
        case .none: outcome = .tied
        case .some(let side): outcome = side == localSide ? .won : .lost
        }

        let mine = state.inningsBatted(by: localSide)
        let theirs = state.inningsBatted(by: localSide.other)
        // In Pass & Play both players share the phone, so "You" would be ambiguous.
        let localName = kind == .passAndPlay ? selfName : "You"
        let nameOf = { (side: PlayerSide) in side == localSide ? localName : opponent }
        let winnerName = result.winner.map(nameOf) ?? ""
        let scorecard = state.innings.map {
            InningsDigest(innings: $0, batterName: nameOf($0.batter), isMine: $0.batter == localSide)
        }

        let summary = MatchSummary(
            opponent: opponent,
            mode: label,
            outcome: outcome,
            myScore: mine?.scoreText ?? "DNB",
            opponentScore: theirs?.scoreText ?? "DNB",
            detail: result.description(winnerName: winnerName),
            kind: kind,
            overs: state.format.overs,
            wickets: state.format.wickets,
            opponentAvatar: opponentAvatar,
            innings: scorecard
        )
        recentMatches.insert(summary, at: 0)
        if recentMatches.count > Self.historyLimit {
            recentMatches.removeLast(recentMatches.count - Self.historyLimit)
        }

        if countsTowardStats {
            var s = profile.stats
            s.matchesPlayed += 1
            switch outcome {
            case .won:
                s.wins += 1
                s.winStreak += 1
                s.bestStreak = max(s.bestStreak, s.winStreak)
            case .lost:
                s.losses += 1
                s.winStreak = 0
            case .tied:
                s.ties += 1
            }
            let runs = mine?.runs ?? 0
            s.totalRuns += runs
            s.highestScore = max(s.highestScore, runs)
            s.totalWickets += theirs?.wickets ?? 0
            for ball in state.allBalls {
                let move = ball.batter == localSide ? ball.batterMove : ball.bowlerMove
                if (1...6).contains(move.number) { s.numberCounts[move.number - 1] += 1 }
            }
            profile.stats = s
        }
        save()
    }

    // MARK: Persistence & sync

    func reset() {
        profile = .generated()
        recentMatches = []
        persistLocal()
    }

    private func save() {
        persistLocal()
        FirebaseService.shared.pushProfile(profile)
    }

    private func persistLocal() {
        if let data = try? JSONEncoder().encode(profile) { defaults.set(data, forKey: profileKey) }
        if let data = try? JSONEncoder().encode(recentMatches) { defaults.set(data, forKey: historyKey) }
    }

    #if DEBUG
    /// Debug `-demoData` only (see `DemoData`): replaces the local profile and history.
    func replaceForDemo(profile: PlayerProfile, history: [MatchSummary]) {
        self.profile = profile
        recentMatches = history
        persistLocal()
    }
    #endif

    /// Called after sign-in. Keeps whichever copy has more matches recorded and pushes the result.
    func merge(remote: PlayerProfile?) {
        // The demo player always wins, so every video take starts from the same data.
        if let remote, remote.stats.matchesPlayed >= profile.stats.matchesPlayed, !LaunchOptions.demoData {
            profile = remote
            persistLocal()
        }
        FirebaseService.shared.pushProfile(profile)
    }
}
