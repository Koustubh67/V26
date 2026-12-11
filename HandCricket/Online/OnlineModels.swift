import Foundation

/// Everything a client needs to play an online match once the lobby has paired two players.
struct OnlineMatchInfo: Hashable {
    let roomId: String
    let isHost: Bool
    let myUid: String
    let myName: String
    let opponentUid: String
    let opponentName: String
    let opponentAvatar: Int
    let format: MatchFormat
    let isPrivate: Bool

    /// Host is always P1 (and calls the toss); guest is P2.
    var localSide: PlayerSide { isHost ? .p1 : .p2 }
    var hostUid: String { isHost ? myUid : opponentUid }
    var guestUid: String { isHost ? opponentUid : myUid }
}

/// How the player entered the online lobby.
enum OnlineFlow: Hashable {
    case quickMatch
    case hostRoom(MatchFormat)
    case joinRoom(String)
}

/// The local player as advertised to the queue / room.
struct LobbyPlayer: Hashable {
    let uid: String
    let name: String
    let avatar: Int
}

/// Lobby failures in domain terms; `OnlineLobbyViewModel` decides how to word them.
enum MatchmakingError: Error, Equatable {
    case queueUnavailable(reason: String)
    case queueLost(reason: String)
    case roomCreationFailed(reason: String)
    case roomLost(reason: String)
    case roomUnreachable(code: String, reason: String)
    case roomNotFound(code: String)
    case ownRoom
    case roomFull(code: String)
    case matchFinished
    case matchStarted
    case joinFailed(reason: String)
    case roomGone
}
