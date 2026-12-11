import Foundation

// MARK: - Basic types

enum PlayerSide: Int, Codable, CaseIterable, Hashable {
    case p1 = 0
    case p2 = 1

    var other: PlayerSide { self == .p1 ? .p2 : .p1 }
}

enum Role: String, Codable, Hashable {
    case bat
    case bowl

    var other: Role { self == .bat ? .bowl : .bat }
    var title: String { self == .bat ? "Bat" : "Bowl" }
}

enum Parity: String, Codable, Hashable {
    case odd
    case even

    var title: String { rawValue.capitalized }
}

struct MatchFormat: Codable, Hashable, Identifiable {
    var overs: Int
    var wickets: Int

    var id: String { "\(overs)x\(wickets)" }
    var totalBalls: Int { overs * 6 }

    static let quickBlitz = MatchFormat(overs: 1, wickets: 1)
    static let classicShort = MatchFormat(overs: 2, wickets: 2)
    static let classicLong = MatchFormat(overs: 5, wickets: 3)
    static let all: [MatchFormat] = [.quickBlitz, .classicShort, .classicLong]

    var title: String {
        switch self {
        case .quickBlitz: return "Super Over"
        case .classicShort: return "Classic"
        case .classicLong: return "Long Game"
        default: return "Custom"
        }
    }

    /// One line on how this format plays differently from the others.
    var blurb: String {
        switch self {
        case .quickBlitz: return "One over, one life. Every ball matters."
        case .classicShort: return "Room for one mistake. Time your powers."
        case .classicLong: return "Build a big innings and plan ahead."
        default: return "\(overs) overs, \(wickets) wickets."
        }
    }

    var subtitle: String {
        "\(overs) over\(overs == 1 ? "" : "s") · \(wickets) wicket\(wickets == 1 ? "" : "s")"
    }

    /// Rough length of a full match (both innings, ~4.5 s per ball), for the format picker.
    var approxMinutes: Int { max(1, Int((Double(totalBalls * 2) * 4.5 / 60).rounded())) }
}

/// A single pick on the 1–6 pad. `number == 0` means the player ran out of time.
struct Move: Codable, Equatable, Hashable {
    var number: Int
    var power: Bool = false

    static let timeout = Move(number: 0, power: false)
    var isTimeout: Bool { number == 0 }
}

enum BallEvent: String, Codable, Equatable {
    case runs
    case wicket
    case dot      // batter timed out
    case wide     // bowler timed out, ball re-bowled
}

struct BallRecord: Codable, Identifiable, Equatable {
    var id: Int                 // delivery index within the match (wides included)
    var innings: Int            // 1 or 2
    var batter: PlayerSide
    var batterMove: Move
    var bowlerMove: Move
    var event: BallEvent
    var runs: Int
    var powerShot: Bool         // batter's 2x Power Shot was consumed on this ball
    var yorker: Bool            // bowler's Yorker Trap was consumed on this ball
    var trapped: [Int]          // numbers covered by the bowler
    var legalBallsAfter: Int    // legal balls in the innings after this delivery

    var bowler: PlayerSide { batter.other }

    var shortLabel: String {
        switch event {
        case .wicket: return "W"
        case .dot: return "•"
        case .wide: return "wd"
        case .runs: return "\(runs)"
        }
    }

    var headline: String {
        switch event {
        case .wicket: return yorker ? "Yorker! Out!" : "Out!"
        case .dot: return "Dot ball"
        case .wide: return "Wide"
        case .runs:
            let words = ["", "Single", "Double", "Three Runs", "Four!", "Five Runs", "Six!"]
            let base = batterMove.number
            let word = (1...6).contains(base) ? words[base] : "\(runs) Runs"
            return powerShot ? "Power \(word)" : word
        }
    }

    var detail: String {
        switch event {
        case .wicket: return "Wicket"
        case .dot: return "Batter timed out"
        case .wide: return "+1 · Bowler timed out"
        case .runs: return powerShot ? "+\(runs) · 2x" : "+\(runs)"
        }
    }
}

struct InningsState: Codable, Equatable {
    var number: Int
    var batter: PlayerSide
    var runs = 0
    var wickets = 0
    var legalBalls = 0
    var batterPowerUsed = false
    var bowlerPowerUsed = false
    var consecutiveBatterTimeouts = 0
    var consecutiveBowlerTimeouts = 0
    var balls: [BallRecord] = []

    var bowler: PlayerSide { batter.other }
    var scoreText: String { "\(runs)/\(wickets)" }
}

enum WinMethod: Equatable {
    case runs(Int)                           // team batting first defended by N runs
    case wickets(Int, ballsLeft: Int)        // chasing team won with N wickets in hand
    case forfeit
}

enum MatchResult: Equatable {
    case won(PlayerSide, WinMethod)
    case tie

    var winner: PlayerSide? {
        if case let .won(side, _) = self { return side }
        return nil
    }
}

struct TossOutcome: Equatable {
    var caller: PlayerSide
    var call: Parity
    var callerNumber: Int
    var otherNumber: Int

    var sum: Int { callerNumber + otherNumber }
    var parity: Parity { sum % 2 == 0 ? .even : .odd }
    var winner: PlayerSide { parity == call ? caller : caller.other }

    func number(of side: PlayerSide) -> Int { side == caller ? callerNumber : otherNumber }
}

// MARK: - Match engine (pure, deterministic)

/// Deterministic rules engine. Both online clients replay the same moves through this
/// engine, so no server-side referee (Cloud Functions) is needed.
struct MatchState: Equatable {
    let format: MatchFormat
    let firstBatter: PlayerSide
    private(set) var innings: [InningsState]
    private(set) var result: MatchResult?
    private(set) var deliveryCount = 0

    /// Consecutive batter timeouts that forfeit the match (PRD §4.2).
    static let batterTimeoutForfeit = 2
    /// Consecutive bowler timeouts that forfeit the match (prevents endless wides).
    static let bowlerTimeoutForfeit = 3

    init(format: MatchFormat, firstBatter: PlayerSide) {
        self.format = format
        self.firstBatter = firstBatter
        self.innings = [InningsState(number: 1, batter: firstBatter)]
    }

    var current: InningsState { innings[innings.count - 1] }
    var inningsNumber: Int { innings.count }
    var isFinished: Bool { result != nil }
    var target: Int? { innings.count == 2 ? innings[0].runs + 1 : nil }
    var runsNeeded: Int? { target.map { max(0, $0 - current.runs) } }
    var ballsRemaining: Int { max(0, format.totalBalls - current.legalBalls) }

    var isFinalBallOfChase: Bool {
        guard innings.count == 2, result == nil else { return false }
        return ballsRemaining == 1 || (current.wickets == format.wickets - 1 && (runsNeeded ?? 99) <= 6)
    }

    func role(of side: PlayerSide) -> Role { current.batter == side ? .bat : .bowl }

    func powerAvailable(for side: PlayerSide) -> Bool {
        guard result == nil else { return false }
        return role(of: side) == .bat ? !current.batterPowerUsed : !current.bowlerPowerUsed
    }

    func inningsBatted(by side: PlayerSide) -> InningsState? {
        innings.first { $0.batter == side }
    }

    var allBalls: [BallRecord] { innings.flatMap(\.balls) }

    /// The last few numbers `side` actually threw (timeouts excluded) — used by the
    /// "Last 3 Balls" mind-game strip.
    func recentMoves(of side: PlayerSide, limit: Int = 3) -> [Int] {
        let moves = allBalls.compactMap { ball -> Int? in
            let move = ball.batter == side ? ball.batterMove : ball.bowlerMove
            return move.isTimeout ? nil : move.number
        }
        return Array(moves.suffix(limit))
    }

    /// Numbers the bowler covers. A Yorker Trap covers the pick and its neighbour
    /// (4 also traps 5; 6 traps 5 because there is no 7).
    static func trapNumbers(for number: Int, yorker: Bool) -> [Int] {
        guard yorker else { return [number] }
        return [number, number == 6 ? 5 : number + 1]
    }

    static func oversText(_ balls: Int) -> String { "\(balls / 6).\(balls % 6)" }

    @discardableResult
    mutating func play(batter batterInput: Move, bowler bowlerInput: Move) -> BallRecord? {
        guard result == nil else { return nil }

        var batterMove = batterInput
        var bowlerMove = bowlerInput
        if !(0...6).contains(batterMove.number) { batterMove = .timeout }
        if !(0...6).contains(bowlerMove.number) { bowlerMove = .timeout }

        var inn = innings.removeLast()

        // Power balls only count when both players actually contested the ball;
        // otherwise they are refunded.
        let contested = !batterMove.isTimeout && !bowlerMove.isTimeout
        let powerShot = contested && batterMove.power && !inn.batterPowerUsed
        let yorker = contested && bowlerMove.power && !inn.bowlerPowerUsed
        batterMove.power = powerShot
        bowlerMove.power = yorker
        let trapped = bowlerMove.isTimeout ? [] : Self.trapNumbers(for: bowlerMove.number, yorker: yorker)

        let event: BallEvent
        var runs = 0
        var legal = true

        if bowlerMove.isTimeout {
            event = .wide
            runs = 1
            legal = false
            inn.consecutiveBowlerTimeouts += 1
            inn.consecutiveBatterTimeouts = batterMove.isTimeout ? inn.consecutiveBatterTimeouts + 1 : 0
        } else if batterMove.isTimeout {
            event = .dot
            inn.consecutiveBatterTimeouts += 1
            inn.consecutiveBowlerTimeouts = 0
        } else {
            inn.consecutiveBatterTimeouts = 0
            inn.consecutiveBowlerTimeouts = 0
            if trapped.contains(batterMove.number) {
                event = .wicket
            } else {
                event = .runs
                runs = batterMove.number * (powerShot ? 2 : 1)
            }
            if powerShot { inn.batterPowerUsed = true }
            if yorker { inn.bowlerPowerUsed = true }
        }

        inn.runs += runs
        if event == .wicket { inn.wickets += 1 }
        if legal { inn.legalBalls += 1 }

        let record = BallRecord(
            id: deliveryCount,
            innings: inn.number,
            batter: inn.batter,
            batterMove: batterMove,
            bowlerMove: bowlerMove,
            event: event,
            runs: runs,
            powerShot: powerShot,
            yorker: yorker,
            trapped: trapped,
            legalBallsAfter: inn.legalBalls
        )
        inn.balls.append(record)
        innings.append(inn)
        deliveryCount += 1
        resolveProgress()
        return record
    }

    mutating func forfeit(by side: PlayerSide) {
        guard result == nil else { return }
        result = .won(side.other, .forfeit)
    }

    private mutating func resolveProgress() {
        let inn = current
        if inn.consecutiveBatterTimeouts >= Self.batterTimeoutForfeit {
            result = .won(inn.bowler, .forfeit)
            return
        }
        if inn.consecutiveBowlerTimeouts >= Self.bowlerTimeoutForfeit {
            result = .won(inn.batter, .forfeit)
            return
        }

        let inningsOver = inn.wickets >= format.wickets || inn.legalBalls >= format.totalBalls

        if innings.count == 2 {
            let target = innings[0].runs + 1
            if inn.runs >= target {
                result = .won(inn.batter, .wickets(format.wickets - inn.wickets, ballsLeft: format.totalBalls - inn.legalBalls))
            } else if inningsOver {
                if inn.runs == target - 1 {
                    result = .tie
                } else {
                    result = .won(inn.bowler, .runs(target - 1 - inn.runs))
                }
            }
        } else if inningsOver {
            innings.append(InningsState(number: 2, batter: inn.bowler))
        }
    }
}

extension MatchResult {
    func description(winnerName: String) -> String {
        switch self {
        case .tie:
            return "Match tied"
        case let .won(_, method):
            switch method {
            case let .runs(margin):
                return "\(winnerName) won by \(margin) run\(margin == 1 ? "" : "s")"
            case let .wickets(wkts, ballsLeft):
                let balls = ballsLeft > 0 ? " (\(ballsLeft) ball\(ballsLeft == 1 ? "" : "s") left)" : ""
                return "\(winnerName) won by \(wkts) wicket\(wkts == 1 ? "" : "s")\(balls)"
            case .forfeit:
                return "\(winnerName) won by forfeit"
            }
        }
    }
}
