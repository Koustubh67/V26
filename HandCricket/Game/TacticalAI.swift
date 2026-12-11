import Foundation

enum AIDifficulty: String, CaseIterable, Identifiable, Codable, Hashable {
    case rookie
    case pro
    case legend

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// Plain-language difficulty for people who don't know the character names yet.
    var level: String {
        switch self {
        case .rookie: return "Easy"
        case .pro: return "Medium"
        case .legend: return "Hard"
        }
    }

    /// 1–3, drawn as a difficulty meter.
    var stars: Int {
        switch self {
        case .rookie: return 1
        case .pro: return 2
        case .legend: return 3
        }
    }

    var blurb: String {
        switch self {
        case .rookie: return "Picks at random. Perfect for learning the game."
        case .pro: return "Watches your favourite numbers and saves its power for the finish."
        case .legend: return "Learns your habits as you play and counters them."
        }
    }

    var icon: String {
        switch self {
        case .rookie: return "leaf.fill"
        case .pro: return "bolt.fill"
        case .legend: return "crown.fill"
        }
    }
}

/// Offline opponent. The Legend tier models the player's habits (frequency, recency and
/// "what do they throw after X" transitions) and plays against that model.
final class TacticalAI {
    let difficulty: AIDifficulty

    /// Player's numbers while batting / bowling (timeouts excluded).
    private(set) var playerBatHistory: [Int] = []
    private(set) var playerBowlHistory: [Int] = []

    init(difficulty: AIDifficulty) {
        self.difficulty = difficulty
    }

    // MARK: Learning

    func observe(_ ball: BallRecord, aiSide: PlayerSide) {
        if ball.batter == aiSide {
            if !ball.bowlerMove.isTimeout { playerBowlHistory.append(ball.bowlerMove.number) }
        } else {
            if !ball.batterMove.isTimeout { playerBatHistory.append(ball.batterMove.number) }
        }
    }

    /// Probability (index 0 = number 1) that the player throws each number next.
    func predict(_ history: [Int], useTransitions: Bool) -> [Double] {
        var weights = Array(repeating: 1.0, count: 6)
        let count = Double(max(1, history.count))
        for (index, number) in history.enumerated() where (1...6).contains(number) {
            let recency = 1.0 + Double(index) / count * 1.5
            weights[number - 1] += recency
        }
        if useTransitions, let last = history.last, history.count >= 2 {
            for i in 1..<history.count where history[i - 1] == last {
                weights[history[i] - 1] += 2.0
            }
        }
        let total = weights.reduce(0, +)
        return weights.map { $0 / total }
    }

    // MARK: Decisions

    func tossNumber() -> Int { Int.random(in: 1...6) }

    func tossDecision() -> Role {
        switch difficulty {
        case .rookie: return Bool.random() ? .bat : .bowl
        case .pro, .legend: return Double.random(in: 0...1) < 0.7 ? .bowl : .bat   // likes to chase
        }
    }

    /// Seconds the AI "thinks" before locking in (purely cosmetic).
    func thinkingDelay() -> Double {
        switch difficulty {
        case .rookie: return Double.random(in: 0.4...1.4)
        case .pro: return Double.random(in: 0.6...1.8)
        case .legend: return Double.random(in: 0.9...2.3)
        }
    }

    func move(for state: MatchState, aiSide: PlayerSide) -> Move {
        let role = state.role(of: aiSide)
        let powerLeft = state.powerAvailable(for: aiSide)
        switch difficulty {
        case .rookie:
            return Move(number: Int.random(in: 1...6), power: powerLeft && Double.random(in: 0...1) < 0.12)
        case .pro:
            return role == .bowl ? proBowl(state, powerLeft) : proBat(state, powerLeft)
        case .legend:
            return role == .bowl ? legendBowl(state, powerLeft) : legendBat(state, powerLeft)
        }
    }

    // MARK: Pro

    private func proBowl(_ state: MatchState, _ powerLeft: Bool) -> Move {
        let probs = predict(playerBatHistory, useTransitions: false)
        let number = Double.random(in: 0...1) < 0.55 ? argmax(probs) + 1 : Int.random(in: 1...6)
        let lateInnings = state.ballsRemaining <= 2 || (state.runsNeeded ?? 99) <= 6
        let usePower = powerLeft && lateInnings && Double.random(in: 0...1) < 0.5
        return Move(number: number, power: usePower)
    }

    private func proBat(_ state: MatchState, _ powerLeft: Bool) -> Move {
        let probs = predict(playerBowlHistory, useTransitions: false)
        let avoid = argmax(probs) + 1
        let options = (1...6).filter { $0 != avoid }
        let number = weightedPick(options, weights: options.map(Double.init))
        let needsBig = (state.runsNeeded ?? 0) >= state.ballsRemaining * 4
        let usePower = powerLeft && (state.ballsRemaining <= 2 || needsBig) && Double.random(in: 0...1) < 0.6
        return Move(number: number, power: usePower)
    }

    // MARK: Legend

    private func legendBowl(_ state: MatchState, _ powerLeft: Bool) -> Move {
        var probs = predict(playerBatHistory, useTransitions: true)

        // Situational read: a batter who needs only a few runs tends to play safe & low.
        if let need = state.runsNeeded, need <= 3 {
            for n in 1...min(3, need + 1) { probs[n - 1] *= 1.6 }
        }

        // Pick the best Yorker pair (n, partner) by covered probability.
        var bestPair = 1
        var bestCoverage = 0.0
        for n in 1...6 {
            let partner = n == 6 ? 5 : n + 1
            let coverage = (probs[n - 1] + probs[partner - 1]) / probs.reduce(0, +)
            if coverage > bestCoverage { bestCoverage = coverage; bestPair = n }
        }
        let critical = state.inningsNumber == 2
            ? (state.ballsRemaining <= 2 || (state.runsNeeded ?? 99) <= 6)
            : state.ballsRemaining <= 1
        if powerLeft && (bestCoverage >= 0.45 || (critical && bestCoverage >= 0.3)) {
            return Move(number: bestPair, power: true)
        }

        // Otherwise sample from a sharpened prediction (with a little noise so it isn't exploitable).
        if Double.random(in: 0...1) < 0.12 { return Move(number: Int.random(in: 1...6)) }
        let sharpened = probs.map { pow($0, 2.2) }
        return Move(number: weightedPick(Array(1...6), weights: sharpened))
    }

    private func legendBat(_ state: MatchState, _ powerLeft: Bool) -> Move {
        let bowlProbs = predict(playerBowlHistory, useTransitions: true)
        let wicketsLeft = state.format.wickets - state.current.wickets
        let outCost: Double = wicketsLeft <= 1 ? 16 : 8

        var values: [Double] = []
        for n in 1...6 {
            let risk = bowlProbs[n - 1]
            var value = Double(n) * (1 - risk) - outCost * risk
            if let need = state.runsNeeded, n >= need {
                value += 6 * (1 - risk)   // a match-winning hit is worth a lot
            }
            values.append(value)
        }

        let number: Int
        if Double.random(in: 0...1) < 0.12 {
            number = Int.random(in: 1...6)
        } else {
            let temperature = 1.4
            let maxValue = values.max() ?? 0
            let weights = values.map { exp(($0 - maxValue) / temperature) }
            number = weightedPick(Array(1...6), weights: weights)
        }

        let risk = bowlProbs[number - 1]
        let behindRate = (state.runsNeeded ?? 0) > state.ballsRemaining * 4
        let lastBalls = state.ballsRemaining <= 2
        let usePower = powerLeft && risk <= 0.16 && number >= 3 && (behindRate || lastBalls || state.inningsNumber == 1 && state.ballsRemaining <= 3)
        return Move(number: number, power: usePower)
    }

    // MARK: Helpers

    private func argmax(_ values: [Double]) -> Int {
        var best = 0
        for i in values.indices where values[i] > values[best] { best = i }
        return best
    }

    private func weightedPick(_ options: [Int], weights: [Double]) -> Int {
        let total = weights.reduce(0, +)
        guard total > 0 else { return options.randomElement() ?? 1 }
        var roll = Double.random(in: 0..<total)
        for (option, weight) in zip(options, weights) {
            if roll < weight { return option }
            roll -= weight
        }
        return options.last ?? 1
    }
}
