import Combine
import Foundation

/// Drives a single match for every mode. The rules live in `MatchState`; this class handles
/// turn flow, timers, the computer opponent, pass-device shields, online sync and reactions.
@MainActor
final class MatchViewModel: ObservableObject {
    enum Phase: Equatable {
        case connecting
        case toss
        case intro
        case picking
        case waiting
        case reveal
        case inningsBreak
        case finished
    }

    enum TossStep: Equatable {
        case call
        case pick
        case waiting
        case reveal
        case decide
        case waitingDecision
        case decided(Role)
    }

    // MARK: Published state

    @Published private(set) var phase: Phase
    @Published private(set) var tossStep: TossStep = .call
    @Published private(set) var tossCall: Parity?
    @Published private(set) var tossOutcome: TossOutcome?
    @Published private(set) var state: MatchState?
    @Published private(set) var lastBall: BallRecord?
    @Published private(set) var revealCount = 0
    @Published var powerArmed = false
    @Published private(set) var lockedNumber: Int?
    @Published private(set) var opponentLocked = false
    @Published private(set) var timerDeadline: Date?
    @Published private(set) var timerDuration: Double = 0
    @Published private(set) var activeSide: PlayerSide = .p1
    @Published private(set) var shieldFor: PlayerSide?
    @Published private(set) var notice: String?
    @Published private(set) var endNote: String?
    /// Career totals for the result screen, refreshed once this match has been recorded.
    @Published private(set) var careerStats = PlayerStats()
    /// Emoji currently floating above the hands.
    @Published private(set) var bubbles: [ReactionBubble] = []
    @Published private(set) var reactionsCoolingDown = false

    struct ReactionBubble: Identifiable, Equatable {
        let id = UUID()
        let side: PlayerSide
        let reaction: Reaction
    }

    let setup: MatchSetup
    let localSide: PlayerSide
    private let ai: TacticalAI?
    private var room: OnlineRoom?

    private var pending: [PlayerSide: Move] = [:]
    private var tossNumbers: [PlayerSide: Int] = [:]
    private var epoch = 0
    private var timerCancellable: AnyCancellable?
    private var timerExpiry: (() -> Void)?
    private var lastTickSecond = -1
    private var watchdogCancellable: AnyCancellable?
    private var waitingSince: Date?
    private var waitingLimit: Double = 0
    private var nextFirstPicker: PlayerSide = .p1
    private var recorded = false
    private var metaSeen = false
    private var tornDown = false
    private var lastStandInReaction = Date.distantPast

    static let shotClock: Double = 5
    static let tossClock: Double = 10
    static let decisionClock: Double = 8
    static let revealDuration: Double = 1.9
    static let inningsBreakDuration: Double = 3.4
    static let opponentGrace: Double = 15
    static let reactionCooldown: Double = 1.2
    static let bubbleLifetime: Double = 2.6

    init(setup: MatchSetup) {
        self.setup = setup
        switch setup.kind {
        case let .ai(difficulty):
            ai = TacticalAI(difficulty: difficulty)
            localSide = .p1
            phase = .toss
        case .passAndPlay:
            ai = nil
            localSide = .p1
            phase = .toss
        case let .online(info):
            ai = nil
            localSide = info.localSide
            phase = .connecting
        case let .standIn(opponent):
            ai = TacticalAI(difficulty: opponent.difficulty)
            localSide = .p1
            phase = .connecting
        }
        tossStep = localSide == .p1 ? .call : .pick
        careerStats = ProfileStore.shared.profile.stats
    }

    // MARK: Mode helpers

    var isPassAndPlay: Bool { if case .passAndPlay = setup.kind { return true } else { return false } }
    var isOnline: Bool { if case .online = setup.kind { return true } else { return false } }
    var isStandIn: Bool { if case .standIn = setup.kind { return true } else { return false } }
    /// Real online matches and stand-in Quick Matches look and play the same way: shot clock,
    /// live badge, forfeit on leaving, "Find another match" at the end, emoji reactions.
    var looksOnline: Bool { isOnline || isStandIn }
    /// The other player's name while we're still "connecting" to them.
    var opponentName: String { name(localSide.other) }

    /// Backs the in-match mute button (the global sound setting).
    var soundEnabled: Bool {
        get { AppSettings.shared.soundEnabled }
        set {
            objectWillChange.send()
            AppSettings.shared.soundEnabled = newValue
        }
    }
    var onlineInfo: OnlineMatchInfo? { if case let .online(info) = setup.kind { return info } else { return nil } }

    /// The side whose controls are currently on screen.
    var padSide: PlayerSide { isPassAndPlay ? activeSide : localSide }

    /// The innings the scoreboard should show. While revealing an innings-ending ball we keep
    /// showing the innings that ball belonged to; the break overlay then introduces the chase.
    var displayedInnings: InningsState? {
        guard let state else { return nil }
        if phase == .reveal, let ball = lastBall, ball.innings < state.inningsNumber {
            return state.innings[ball.innings - 1]
        }
        return state.current
    }

    var mode: MatchMode { setup.mode }

    func name(_ side: PlayerSide) -> String {
        switch setup.kind {
        case let .ai(difficulty):
            return side == .p1 ? ProfileStore.shared.profile.displayName : difficulty.title
        case let .passAndPlay(p1, p2):
            return side == .p1 ? p1 : p2
        case let .online(info):
            return side == localSide ? info.myName : info.opponentName
        case let .standIn(opponent):
            return side == localSide ? ProfileStore.shared.profile.displayName : opponent.name
        }
    }

    /// Short label for hand panels and headlines: "You", or the other player's name.
    func label(_ side: PlayerSide) -> String {
        if isPassAndPlay { return name(side) }
        return side == localSide ? "You" : name(side)
    }

    /// Avatar for a side, when it has one (Solo opponents use their difficulty icon instead).
    func avatar(_ side: PlayerSide) -> Int? {
        switch setup.kind {
        case .ai: return side == localSide ? ProfileStore.shared.profile.avatarId : nil
        case .passAndPlay: return nil
        case let .online(info): return side == localSide ? ProfileStore.shared.profile.avatarId : info.opponentAvatar
        case let .standIn(opponent): return side == localSide ? ProfileStore.shared.profile.avatarId : opponent.avatar
        }
    }

    var difficulty: AIDifficulty? {
        if case let .ai(difficulty) = setup.kind { return difficulty }
        return nil
    }

    /// Title for the in-match header, e.g. "vs Legend" or "Pass & Play".
    var headerTitle: String {
        isPassAndPlay ? "\(name(.p1)) vs \(name(.p2))" : "vs \(name(localSide.other))"
    }

    /// Mode and format line under the header, e.g. "Solo · Hard · Classic".
    var headerSubtitle: String {
        let modeText: String
        switch setup.kind {
        case let .ai(difficulty): modeText = "Solo · \(difficulty.level)"
        case .passAndPlay: modeText = "Pass & Play"
        case let .online(info): modeText = info.isPrivate ? "Friends room" : "Quick Match"
        case .standIn: modeText = "Quick Match"
        }
        return "\(modeText) · \(setup.format.title)"
    }

    /// Label saved with the match history.
    var historyLabel: String {
        switch setup.kind {
        case let .ai(difficulty): return "Solo · \(difficulty.title)"
        case .passAndPlay: return "Pass & Play"
        case let .online(info): return info.isPrivate ? "Friends room" : "Quick Match"
        case .standIn: return "Quick Match"
        }
    }

    var showsShotClock: Bool {
        switch setup.kind {
        case .ai: return AppSettings.shared.aiShotClock
        case .passAndPlay: return false
        case .online, .standIn: return true
        }
    }

    // MARK: Lifecycle

    func onAppear() {
        SoundEngine.shared.start()
        Haptics.shared.prepare()
        SoundEngine.shared.setCrowd(0.12)
        if let info = onlineInfo {
            connect(info)
        } else if isStandIn {
            // Same short "entering the match" moment as a real online match.
            after(Double.random(in: 1.0...1.8)) { [weak self] in
                guard let self, self.phase == .connecting else { return }
                self.phase = .toss
                self.tossStep = .call
                self.startTimer(Self.tossClock) { [weak self] in self?.autoToss() }
            }
        }
    }

    func teardown() {
        guard !tornDown else { return }
        tornDown = true
        epoch += 1
        stopTimer()
        watchdogCancellable = nil
        room?.close()
        SoundEngine.shared.setCrowd(0)
    }

    /// Leaving mid-match. Online this concedes the match (recorded as a loss).
    func quit() {
        if looksOnline, phase != .finished, phase != .connecting {
            room?.declareForfeit(loserUid: onlineInfo?.myUid ?? "")
            concede(loser: localSide, note: "You left the match")
        }
        teardown()
    }

    func rematch() {
        guard !looksOnline else { return }
        epoch += 1
        stopTimer()
        state = nil
        lastBall = nil
        pending = [:]
        tossNumbers = [:]
        tossOutcome = nil
        tossCall = nil
        recorded = false
        endNote = nil
        shieldFor = nil
        lockedNumber = nil
        opponentLocked = false
        powerArmed = false
        activeSide = .p1
        tossStep = .call
        phase = .toss
        SoundEngine.shared.setCrowd(0.12)
    }

    // MARK: Toss

    func chooseCall(_ parity: Parity) {
        guard phase == .toss, tossStep == .call else { return }
        Haptics.shared.selection()
        SoundEngine.shared.play(.tap)
        tossCall = parity
        tossStep = .pick
    }

    func pickTossNumber(_ number: Int) {
        guard phase == .toss, tossStep == .pick, shieldFor == nil, (1...6).contains(number) else { return }
        Haptics.shared.lockIn()
        SoundEngine.shared.play(.lock)

        switch setup.kind {
        case .ai:
            tossNumbers[.p1] = number
            tossNumbers[.p2] = ai?.tossNumber() ?? Int.random(in: 1...6)
            revealToss()
        case .passAndPlay:
            tossNumbers[activeSide] = number
            if activeSide == .p1 {
                activeSide = .p2
                shieldFor = .p2
            } else {
                revealToss()
            }
        case .standIn:
            stopTimer()
            tossNumbers[localSide] = number
            tossStep = .waiting
            let theirs = ai?.tossNumber() ?? Int.random(in: 1...6)
            after(Double.random(in: 0.7...2.0)) { [weak self] in
                guard let self else { return }
                self.tossNumbers[self.localSide.other] = theirs
                self.revealToss()
            }
        case .online:
            stopTimer()
            tossNumbers[localSide] = number
            tossStep = .waiting
            var payload: [String: Any] = ["n": number]
            if localSide == .p1 { payload["call"] = (tossCall ?? .odd).rawValue }
            startWaiting(limit: Self.tossClock + Self.opponentGrace)
            let token = epoch
            room?.submit(turn: "toss", payload: payload) { [weak self] _ in
                guard let self, self.epoch == token else { return }
                self.room?.observeOpponentMove(turn: "toss") { [weak self] value in
                    self?.receiveOpponentToss(value)
                }
            }
        }
    }

    private func receiveOpponentToss(_ value: [String: Any]) {
        guard tossOutcome == nil, let number = (value["n"] as? NSNumber)?.intValue else { return }
        tossNumbers[localSide.other] = (1...6).contains(number) ? number : 1
        if localSide == .p2 {
            tossCall = Parity(rawValue: value["call"] as? String ?? "") ?? .odd
        }
        room?.stopObserving(turn: "toss")
        revealToss()
    }

    private func revealToss() {
        guard let call = tossCall, let p1 = tossNumbers[.p1], let p2 = tossNumbers[.p2] else { return }
        stopWaiting()
        stopTimer()
        tossOutcome = TossOutcome(caller: .p1, call: call, callerNumber: p1, otherNumber: p2)
        tossStep = .reveal
        SoundEngine.shared.play(.reveal)
        after(1.8) { [weak self] in self?.enterDecision() }
    }

    private func enterDecision() {
        guard let winner = tossOutcome?.winner else { return }
        switch setup.kind {
        case .ai:
            if winner == localSide {
                tossStep = .decide
            } else {
                let role = ai?.tossDecision() ?? .bat
                tossStep = .decided(role)
                after(1.4) { [weak self] in self?.startMatch(firstBatter: role == .bat ? winner : winner.other) }
            }
        case .passAndPlay:
            activeSide = winner
            tossStep = .decide
        case .standIn:
            if winner == localSide {
                tossStep = .decide
                startTimer(Self.decisionClock) { [weak self] in self?.decide(.bat) }
            } else {
                tossStep = .waitingDecision
                let role = ai?.tossDecision() ?? .bat
                after(Double.random(in: 1.0...2.2)) { [weak self] in
                    guard let self else { return }
                    self.tossStep = .decided(role)
                    self.after(1.2) { [weak self] in self?.startMatch(firstBatter: role == .bat ? winner : winner.other) }
                }
            }
        case .online:
            if winner == localSide {
                tossStep = .decide
                startTimer(Self.decisionClock) { [weak self] in self?.decide(.bat) }
            } else {
                tossStep = .waitingDecision
                startWaiting(limit: Self.decisionClock + Self.opponentGrace)
                room?.observeDecision { [weak self] by, role in
                    guard let self, self.tossStep == .waitingDecision, by != self.onlineInfo?.myUid else { return }
                    self.stopWaiting()
                    self.tossStep = .decided(role)
                    self.after(1.2) { [weak self] in self?.startMatch(firstBatter: role == .bat ? winner : winner.other) }
                }
            }
        }
    }

    func decide(_ role: Role) {
        guard tossStep == .decide, let winner = tossOutcome?.winner else { return }
        stopTimer()
        Haptics.shared.lockIn()
        SoundEngine.shared.play(.lock)
        tossStep = .decided(role)
        room?.writeDecision(role)
        after(1.2) { [weak self] in self?.startMatch(firstBatter: role == .bat ? winner : winner.other) }
    }

    private func autoToss() {
        guard phase == .toss else { return }
        switch tossStep {
        case .call:
            chooseCall(Bool.random() ? .odd : .even)
            pickTossNumber(Int.random(in: 1...6))
        case .pick:
            pickTossNumber(Int.random(in: 1...6))
        default:
            break
        }
    }

    // MARK: Innings flow

    private func startMatch(firstBatter: PlayerSide) {
        state = MatchState(format: setup.format, firstBatter: firstBatter)
        nextFirstPicker = firstBatter
        phase = .intro
        SoundEngine.shared.crowdBurst(0.45, duration: 1.2)
        after(1.8) { [weak self] in self?.beginDelivery() }
    }

    private func beginDelivery() {
        guard let state, !state.isFinished else { return }
        epoch += 1
        pending = [:]
        lockedNumber = nil
        opponentLocked = false
        powerArmed = false
        shieldFor = nil
        notice = nil
        phase = .picking

        let crowd: Float = state.isFinalBallOfChase ? 0.6 : (state.inningsNumber == 2 ? 0.2 : 0.12)
        SoundEngine.shared.setCrowd(crowd)

        let delivery = state.deliveryCount
        switch setup.kind {
        case .ai:
            activeSide = localSide
            if AppSettings.shared.aiShotClock {
                startTimer(Self.shotClock) { [weak self] in self?.submit(.timeout, for: self?.localSide ?? .p1) }
            }
            if let ai {
                let aiMove = ai.move(for: state, aiSide: localSide.other)
                after(ai.thinkingDelay()) { [weak self] in
                    guard let self else { return }
                    self.pending[self.localSide.other] = aiMove
                    self.opponentLocked = true
                    self.tryResolve()
                }
            }
        case .passAndPlay:
            activeSide = nextFirstPicker
        case .standIn:
            activeSide = localSide
            startTimer(Self.shotClock) { [weak self] in self?.submit(.timeout, for: self?.localSide ?? .p1) }
            if let ai {
                let move = ai.move(for: state, aiSide: localSide.other)
                after(Self.humanThinkingDelay()) { [weak self] in
                    guard let self else { return }
                    self.pending[self.localSide.other] = move
                    self.opponentLocked = true
                    self.tryResolve()
                }
            }
        case .online:
            activeSide = localSide
            startTimer(Self.shotClock) { [weak self] in self?.submit(.timeout, for: self?.localSide ?? .p1) }
            startWaiting(limit: Self.shotClock + Self.opponentGrace)
            room?.observeOpponentLocked(turn: "\(delivery)") { [weak self] in
                self?.opponentLocked = true
            }
        }
    }

    func tapNumber(_ number: Int) {
        guard phase == .picking, shieldFor == nil, let state, (1...6).contains(number) else { return }
        let side = padSide
        let power = powerArmed && state.powerAvailable(for: side)
        submit(Move(number: number, power: power), for: side)
    }

    func togglePower() {
        guard phase == .picking, let state, state.powerAvailable(for: padSide) else { return }
        powerArmed.toggle()
        Haptics.shared.impact(.medium)
        SoundEngine.shared.play(.tap)
    }

    func dismissShield() {
        Haptics.shared.tap()
        shieldFor = nil
    }

    private func submit(_ move: Move, for side: PlayerSide) {
        guard phase == .picking, pending[side] == nil, let state else { return }
        stopTimer()
        if move.isTimeout {
            Haptics.shared.impact(.soft)
            notice = "Time's up!"
        } else {
            Haptics.shared.lockIn()
            SoundEngine.shared.play(.lock)
        }
        pending[side] = move

        switch setup.kind {
        case .ai, .standIn:
            lockedNumber = move.isTimeout ? nil : move.number
            phase = .waiting
            tryResolve()
        case .passAndPlay:
            powerArmed = false
            if pending.count == 2 {
                tryResolve()
            } else {
                activeSide = side.other
                shieldFor = side.other
            }
        case .online:
            lockedNumber = move.isTimeout ? nil : move.number
            phase = .waiting
            let delivery = state.deliveryCount
            let token = epoch
            room?.submit(turn: "\(delivery)", payload: ["n": move.number, "p": move.power]) { [weak self] error in
                guard let self, self.epoch == token else { return }
                if error != nil { self.notice = "Sync hiccup — retrying…" }
                self.room?.observeOpponentMove(turn: "\(delivery)") { [weak self] value in
                    self?.receiveOpponentMove(value, delivery: delivery)
                }
            }
        }
    }

    private func receiveOpponentMove(_ value: [String: Any], delivery: Int) {
        guard let state, state.deliveryCount == delivery, pending[localSide.other] == nil else { return }
        let number = (value["n"] as? NSNumber)?.intValue ?? 0
        let power = (value["p"] as? NSNumber)?.boolValue ?? false
        pending[localSide.other] = Move(number: (0...6).contains(number) ? number : 0, power: power)
        opponentLocked = true
        room?.stopObserving(turn: "\(delivery)")
        tryResolve()
    }

    private func tryResolve() {
        guard var current = state,
              let batterMove = pending[current.current.batter],
              let bowlerMove = pending[current.current.bowler] else { return }
        stopTimer()
        stopWaiting()
        let inningsBefore = current.inningsNumber
        guard let record = current.play(batter: batterMove, bowler: bowlerMove) else { return }
        state = current
        ai?.observe(record, aiSide: localSide.other)
        if isPassAndPlay { nextFirstPicker = activeSide }   // whoever holds the phone goes first next ball
        if isStandIn { standInReacts(to: record) }

        lastBall = record
        revealCount += 1
        shieldFor = nil
        notice = nil
        phase = .reveal
        SoundEngine.shared.play(.reveal, volume: 0.8)
        after(0.45) {
            SoundEngine.shared.playBall(record)
            Haptics.shared.ball(record)
        }
        if let info = onlineInfo, info.isHost { room?.writeScore(current) }
        after(Self.revealDuration) { [weak self] in self?.advance(from: inningsBefore) }
    }

    private func advance(from inningsBefore: Int) {
        guard let state else { return }
        if state.isFinished {
            finish()
        } else if state.inningsNumber != inningsBefore {
            phase = .inningsBreak
            SoundEngine.shared.crowdBurst(0.5, duration: 1.5)
            if isPassAndPlay { nextFirstPicker = state.current.batter }
            after(Self.inningsBreakDuration) { [weak self] in self?.beginDelivery() }
        } else {
            beginDelivery()
        }
    }

    private func finish() {
        guard let state, let result = state.result, !recorded else { return }
        recorded = true
        epoch += 1
        stopTimer()
        stopWaiting()
        phase = .finished

        // Silence the ambient crowd first; the win roar below then settles back to silence
        // instead of leaving a murmur running on the result screen.
        SoundEngine.shared.setCrowd(0)
        if isPassAndPlay || result.winner == localSide {
            SoundEngine.shared.play(.win)
            SoundEngine.shared.crowdBurst(0.9, duration: 2.2)
            Haptics.shared.win()
        } else {
            SoundEngine.shared.play(.lose)
            Haptics.shared.lose()
        }

        ProfileStore.shared.record(
            state: state,
            localSide: localSide,
            selfName: name(localSide),
            opponent: name(localSide.other),
            opponentAvatar: avatar(localSide.other),
            kind: mode,
            label: historyLabel
        )
        careerStats = ProfileStore.shared.profile.stats
        if isOnline {
            room?.markFinished()
            room?.close()
        }
    }

    private func concede(loser: PlayerSide, note: String) {
        if state == nil { state = MatchState(format: setup.format, firstBatter: .p1) }
        state?.forfeit(by: loser)
        endNote = note
        finish()
    }

    // MARK: Reactions

    /// Emoji are for matches against another player (or a stand-in), while the match is live.
    var canReact: Bool {
        looksOnline && [.toss, .intro, .picking, .waiting, .reveal, .inningsBreak].contains(phase)
    }

    func send(_ reaction: Reaction) {
        guard canReact, !reactionsCoolingDown else { return }
        Haptics.shared.tap()
        show(reaction, from: localSide)
        reactionsCoolingDown = true
        later(Self.reactionCooldown) { [weak self] in self?.reactionsCoolingDown = false }
        if isOnline { room?.sendReaction(reaction.rawValue) }
        if isStandIn, Double.random(in: 0...1) < 0.55, let reply = reaction.comebacks.randomElement() {
            standInReact(reply, after: Double.random(in: 1.0...2.2), minimumGap: 2.5)
        }
    }

    private func show(_ reaction: Reaction, from side: PlayerSide) {
        let bubble = ReactionBubble(side: side, reaction: reaction)
        bubbles.append(bubble)
        if bubbles.count > 6 { bubbles.removeFirst(bubbles.count - 6) }
        if side != localSide { Haptics.shared.impact(.light) }
        later(Self.bubbleLifetime) { [weak self] in self?.bubbles.removeAll { $0.id == bubble.id } }
    }

    /// The stand-in sometimes reacts to big moments, like a real player would.
    private func standInReacts(to ball: BallRecord) {
        let standIn = localSide.other
        let options: [Reaction]
        let chance: Double
        switch ball.event {
        case .wicket where ball.bowler == standIn: options = [.cool, .laugh, .strong]; chance = 0.55
        case .wicket: options = [.shocked, .angry, .pray]; chance = 0.35
        case .runs where ball.runs >= 6 && ball.batter == standIn: options = [.fire, .strong, .cool]; chance = 0.45
        case .runs where ball.runs >= 6: options = [.shocked, .clap, .angry]; chance = 0.3
        default: return
        }
        guard Double.random(in: 0...1) < chance, let pick = options.randomElement() else { return }
        standInReact(pick, after: Double.random(in: 0.9...1.7), minimumGap: 4)
    }

    private func standInReact(_ reaction: Reaction, after delay: Double, minimumGap: Double) {
        guard Date().timeIntervalSince(lastStandInReaction) > minimumGap else { return }
        lastStandInReaction = Date()
        later(delay) { [weak self] in
            guard let self, self.canReact else { return }
            self.show(reaction, from: self.localSide.other)
        }
    }

    /// How long a person takes to pick: usually 1–2.5 s, sometimes a longer think.
    /// Always inside the shot clock.
    nonisolated static func humanThinkingDelay() -> Double {
        let base = Double.random(in: 0.8...2.5)
        return Double.random(in: 0...1) < 0.18 ? base + Double.random(in: 0.6...1.5) : base
    }

    // MARK: Online plumbing

    private func connect(_ info: OnlineMatchInfo) {
        let room = OnlineRoom(info: info)
        self.room = room
        room.observeMeta { [weak self] meta in self?.handleMeta(meta) }
        let token = epoch
        after(15) { [weak self] in
            guard let self, self.epoch == token, !self.metaSeen, self.phase == .connecting else { return }
            self.endNote = "Couldn't reach the match room. Your rival may have left."
            self.recorded = true
            self.phase = .finished
            self.room?.close()
        }
    }

    private func handleMeta(_ meta: [String: Any]?) {
        guard let info = onlineInfo, phase != .finished else { return }
        guard let meta else {
            if metaSeen { opponentVanished() }
            return
        }
        guard meta["hostUid"] as? String == info.hostUid,
              meta["guestUid"] as? String == info.guestUid else { return }

        if !metaSeen {
            metaSeen = true
            room?.joinPresence()
            room?.observeReactions { [weak self] index in
                guard let self, let reaction = Reaction(rawValue: index), self.canReact else { return }
                self.show(reaction, from: self.localSide.other)
            }
            phase = .toss
            tossStep = localSide == .p1 ? .call : .pick
            startTimer(Self.tossClock) { [weak self] in self?.autoToss() }
            startWatchdog()
        }

        if let loserUid = meta["forfeitUid"] as? String {
            let loser: PlayerSide = loserUid == info.myUid ? localSide : localSide.other
            concede(loser: loser, note: loser == localSide ? "You forfeited the match" : "\(info.opponentName) left the match")
        }
    }

    private func opponentVanished() {
        guard phase != .finished else { return }
        concede(loser: localSide.other, note: "\(onlineInfo?.opponentName ?? "Rival") left the match")
    }

    private func startWaiting(limit: Double) {
        waitingSince = Date()
        waitingLimit = limit
    }

    private func stopWaiting() {
        waitingSince = nil
    }

    private func startWatchdog() {
        watchdogCancellable = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.watchdogTick() }
    }

    private func watchdogTick() {
        guard let since = waitingSince, phase != .finished, let info = onlineInfo else { return }
        let waited = Date().timeIntervalSince(since)
        let ourTurnDone = phase == .waiting || tossStep == .waiting || tossStep == .waitingDecision
        if ourTurnDone && waited > Self.shotClock + 2 {
            let remaining = Int(max(0, waitingLimit - waited))
            notice = "Waiting for \(info.opponentName)… (\(remaining)s)"
        }
        // Only claim the win if *we* are online; otherwise it's our connection that's down.
        if waited > waitingLimit, FirebaseService.shared.isConnected, ourTurnDone {
            room?.declareForfeit(loserUid: info.opponentUid)
            concede(loser: localSide.other, note: "\(info.opponentName) stopped responding")
        }
    }

    // MARK: Timers

    private func startTimer(_ duration: Double, onExpire: @escaping () -> Void) {
        stopTimer()
        timerDuration = duration
        timerDeadline = Date().addingTimeInterval(duration)
        timerExpiry = onExpire
        lastTickSecond = Int(duration.rounded(.up))
        timerCancellable = Timer.publish(every: 0.1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.timerTick() }
    }

    private func stopTimer() {
        timerCancellable = nil
        timerDeadline = nil
        timerExpiry = nil
    }

    private func timerTick() {
        guard let deadline = timerDeadline else { return }
        let remaining = deadline.timeIntervalSinceNow
        let second = Int(max(0, remaining).rounded(.up))
        if second != lastTickSecond {
            lastTickSecond = second
            if (1...3).contains(second) { SoundEngine.shared.play(.tick, volume: 0.7) }
        }
        if remaining <= 0 {
            let action = timerExpiry
            stopTimer()
            action?()
        }
    }

    /// Like `after`, but survives new deliveries (only the end of the match cancels it).
    private func later(_ delay: Double, _ block: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.tornDown else { return }
            block()
        }
    }

    private func after(_ delay: Double, _ block: @escaping () -> Void) {
        let token = epoch
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.epoch == token, !self.tornDown else { return }
            block()
        }
    }
}
