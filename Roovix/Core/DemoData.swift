#if DEBUG
import Foundation

/// The `-demoData` player: a played-in profile for screenshots and the app video.
///
/// Every match is played ball by ball through the real `MatchState` with a seeded generator and
/// recorded through `ProfileStore.record`, so scores, scorecards, form and stats all agree.
/// The same data loads at every launch, so each video take starts identical.
@MainActor
enum DemoData {
    private struct Game {
        let kind: MatchMode
        let label: String
        let opponent: String
        let avatar: Int?
        let format: MatchFormat
        let outcome: MatchSummary.Outcome
        /// How long ago it was played.
        let hoursAgo: Double
    }

    static let playerName = "Sam_Sixes"
    static let playerAvatar = 5  // Captain
    static let passAndPlayFriend = "Priya"

    /// Newest first. The last three counted results are wins, so the Play tab shows a streak.
    private static let games: [Game] = [
        Game(kind: .quick, label: "Quick Match", opponent: "Kabir07", avatar: 1, format: .quickBlitz, outcome: .won, hoursAgo: 0.4),
        Game(kind: .solo, label: "Solo · Legend", opponent: "Legend", avatar: nil, format: .classicShort, outcome: .won, hoursAgo: 2.5),
        Game(kind: .friends, label: "Friends room", opponent: "Meera99", avatar: 6, format: .classicShort, outcome: .won, hoursAgo: 23),
        Game(kind: .passAndPlay, label: "Pass & Play", opponent: passAndPlayFriend, avatar: nil, format: .quickBlitz, outcome: .lost, hoursAgo: 26),
        Game(kind: .quick, label: "Quick Match", opponent: "Zara_11", avatar: 2, format: .quickBlitz, outcome: .lost, hoursAgo: 50),
        Game(kind: .solo, label: "Solo · Pro", opponent: "Pro", avatar: nil, format: .classicLong, outcome: .won, hoursAgo: 74),
        Game(kind: .quick, label: "Quick Match", opponent: "Dev_Hits6", avatar: 4, format: .quickBlitz, outcome: .tied, hoursAgo: 98),
        Game(kind: .friends, label: "Friends room", opponent: "Meera99", avatar: 6, format: .quickBlitz, outcome: .lost, hoursAgo: 122),
        Game(kind: .solo, label: "Solo · Rookie", opponent: "Rookie", avatar: nil, format: .classicShort, outcome: .won, hoursAgo: 146),
        Game(kind: .quick, label: "Quick Match", opponent: "Ali_77", avatar: 0, format: .classicShort, outcome: .won, hoursAgo: 194),
    ]

    /// Career before the matches above, so the Profile tab looks played-in.
    private static var earlierStats: PlayerStats {
        var stats = PlayerStats()
        stats.matchesPlayed = 31
        stats.wins = 19
        stats.losses = 11
        stats.ties = 1
        stats.totalRuns = 418
        stats.totalWickets = 54
        stats.highestScore = 31
        stats.bestStreak = 6
        stats.numberCounts = [38, 47, 52, 63, 49, 58]
        return stats
    }

    static func load(into store: ProfileStore) {
        let profile = PlayerProfile(displayName: playerName, avatarId: playerAvatar,
                                    createdAt: Date().addingTimeInterval(-40 * 86_400).timeIntervalSince1970,
                                    stats: earlierStats)
        store.replaceForDemo(profile: profile, history: [])
        for (index, game) in games.enumerated().reversed() {
            guard let state = play(game, seedBase: UInt64(index + 1) * 1_000) else { continue }
            store.record(state: state, localSide: .p1,
                         selfName: game.kind == .passAndPlay ? playerName : "You",
                         opponent: game.opponent, opponentAvatar: game.avatar,
                         kind: game.kind, label: game.label)
        }
        let now = Date()
        let dated = zip(store.recentMatches, games).map { match, game -> MatchSummary in
            var match = match
            match.date = now.addingTimeInterval(-game.hoursAgo * 3_600)
            return match
        }
        store.replaceForDemo(profile: store.profile, history: dated)
    }

    /// The first seeded match with the wanted outcome for `.p1` and a respectable score.
    private static func play(_ game: Game, seedBase: UInt64) -> MatchState? {
        let minimumRuns = game.format.totalBalls * 2
        for seed in seedBase..<(seedBase + 50_000) {
            var rng = SplitMix64(seed: seed)
            var state = MatchState(format: game.format, firstBatter: rng.next() % 2 == 0 ? .p1 : .p2)
            while state.result == nil {
                let batter = Move(number: Int(rng.next() % 6) + 1)
                let bowler = Move(number: Int(rng.next() % 6) + 1)
                _ = state.play(batter: batter, bowler: bowler)
            }
            guard let result = state.result else { continue }
            let outcome: MatchSummary.Outcome = result.winner.map { $0 == .p1 ? .won : .lost } ?? .tied
            let scoresWell = state.innings.allSatisfy { $0.runs >= minimumRuns / 2 }
                && state.innings.contains { $0.runs >= minimumRuns }
            if outcome == game.outcome && (scoresWell || outcome == .tied) { return state }
        }
        return nil
    }
}

/// Small, fast, seedable generator, so the demo matches are identical on every launch.
private struct SplitMix64 {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
#endif
