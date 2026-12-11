import Foundation

/// Who the local player is facing.
enum MatchKind: Hashable {
    case ai(AIDifficulty)
    case passAndPlay(String, String)
    case online(OnlineMatchInfo)
    /// Quick Match when nobody else is searching: the computer plays, presented as a player.
    case standIn(StandInOpponent)

    /// The broad game mode, used for history, filters and each mode's visual identity.
    var mode: MatchMode {
        switch self {
        case .ai: return .solo
        case .passAndPlay: return .passAndPlay
        case let .online(info): return info.isPrivate ? .friends : .quick
        case .standIn: return .quick
        }
    }
}

/// The player a quiet Quick Match falls back to, so nobody is left waiting.
/// The computer plays its moves at `difficulty`, with human-like timing.
struct StandInOpponent: Hashable {
    let name: String
    let avatar: Int
    let difficulty: AIDifficulty
}

/// The four ways to play. Stored with every finished match so history can tell them apart.
enum MatchMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case quick
    case friends
    case solo
    case passAndPlay

    var id: String { rawValue }
    var isOnline: Bool { self == .quick || self == .friends }
    /// Pass & Play is two people on one phone, so it never counts toward career stats.
    var countsTowardStats: Bool { self != .passAndPlay }
}

/// Everything needed to start a match.
struct MatchSetup: Identifiable, Hashable {
    let id = UUID()
    var kind: MatchKind
    var format: MatchFormat

    var mode: MatchMode { kind.mode }
}
