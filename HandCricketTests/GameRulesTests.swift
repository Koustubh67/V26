import XCTest
@testable import HandCricket

final class GameRulesTests: XCTestCase {
    private func move(_ n: Int, power: Bool = false) -> Move { Move(number: n, power: power) }

    func testRunsAndWicket() {
        var s = MatchState(format: .quickBlitz, firstBatter: .p1)
        let r1 = s.play(batter: move(6), bowler: move(2))
        XCTAssertEqual(r1?.event, .runs)
        XCTAssertEqual(r1?.runs, 6)
        let r2 = s.play(batter: move(4), bowler: move(4))
        XCTAssertEqual(r2?.event, .wicket)
        // 1 wicket format: innings 1 over, p2 now bats chasing 7
        XCTAssertEqual(s.inningsNumber, 2)
        XCTAssertEqual(s.target, 7)
        XCTAssertEqual(s.current.batter, .p2)
    }

    func testPowerShotDoublesAndIsConsumedOnce() {
        var s = MatchState(format: .classicShort, firstBatter: .p1)
        let r1 = s.play(batter: move(6, power: true), bowler: move(1))
        XCTAssertEqual(r1?.runs, 12)
        XCTAssertTrue(r1?.powerShot ?? false)
        XCTAssertFalse(s.powerAvailable(for: .p1))
        let r2 = s.play(batter: move(6, power: true), bowler: move(1))
        XCTAssertEqual(r2?.runs, 6, "second power shot in the same innings must not double")
    }

    func testPowerShotStillOutWhenMatched() {
        var s = MatchState(format: .classicShort, firstBatter: .p1)
        let r = s.play(batter: move(5, power: true), bowler: move(5))
        XCTAssertEqual(r?.event, .wicket)
        XCTAssertEqual(r?.runs, 0)
        XCTAssertFalse(s.powerAvailable(for: .p1))
    }

    func testYorkerTrapsNeighbour() {
        XCTAssertEqual(MatchState.trapNumbers(for: 4, yorker: true), [4, 5])
        XCTAssertEqual(MatchState.trapNumbers(for: 6, yorker: true), [6, 5])
        var s = MatchState(format: .classicShort, firstBatter: .p1)
        let r = s.play(batter: move(5), bowler: move(4, power: true))
        XCTAssertEqual(r?.event, .wicket)
        XCTAssertTrue(r?.yorker ?? false)
        XCTAssertFalse(s.powerAvailable(for: .p2))
    }

    func testPowersResetForSecondInnings() {
        var s = MatchState(format: .quickBlitz, firstBatter: .p1)
        s.play(batter: move(3, power: true), bowler: move(1, power: true))
        s.play(batter: move(2), bowler: move(2))       // wicket → innings 2
        XCTAssertEqual(s.inningsNumber, 2)
        XCTAssertTrue(s.powerAvailable(for: .p1))
        XCTAssertTrue(s.powerAvailable(for: .p2))
    }

    func testBowlerTimeoutIsWideAndRebowled() {
        var s = MatchState(format: .quickBlitz, firstBatter: .p1)
        let r = s.play(batter: move(6, power: true), bowler: .timeout)
        XCTAssertEqual(r?.event, .wide)
        XCTAssertEqual(r?.runs, 1)
        XCTAssertEqual(s.current.legalBalls, 0)
        XCTAssertTrue(s.powerAvailable(for: .p1), "power shot refunded on a wide")
    }

    func testBatterTimeoutDotAndForfeitAfterTwo() {
        var s = MatchState(format: .quickBlitz, firstBatter: .p1)
        let r = s.play(batter: .timeout, bowler: move(3))
        XCTAssertEqual(r?.event, .dot)
        XCTAssertEqual(s.current.legalBalls, 1)
        XCTAssertNil(s.result)
        s.play(batter: .timeout, bowler: move(3))
        XCTAssertEqual(s.result, .won(.p2, .forfeit))
    }

    func testThreeBowlerTimeoutsForfeit() {
        var s = MatchState(format: .quickBlitz, firstBatter: .p1)
        s.play(batter: move(1), bowler: .timeout)
        s.play(batter: move(1), bowler: .timeout)
        XCTAssertNil(s.result)
        s.play(batter: move(1), bowler: .timeout)
        XCTAssertEqual(s.result, .won(.p1, .forfeit))
    }

    func testChaseWinByWickets() {
        var s = MatchState(format: .quickBlitz, firstBatter: .p1)
        s.play(batter: move(4), bowler: move(1))
        s.play(batter: move(2), bowler: move(2))   // p1 all out for 4 → target 5
        s.play(batter: move(6), bowler: move(1))   // p2 chases in one ball
        XCTAssertEqual(s.result, .won(.p2, .wickets(1, ballsLeft: 5)))
    }

    func testDefendByRunsAndTie() {
        var s = MatchState(format: .quickBlitz, firstBatter: .p1)
        s.play(batter: move(5), bowler: move(1))
        s.play(batter: move(3), bowler: move(3))   // target 6
        s.play(batter: move(2), bowler: move(1))
        s.play(batter: move(4), bowler: move(4))   // p2 out on 2
        XCTAssertEqual(s.result, .won(.p1, .runs(3)))

        var t = MatchState(format: .quickBlitz, firstBatter: .p1)
        t.play(batter: move(5), bowler: move(1))
        t.play(batter: move(3), bowler: move(3))
        t.play(batter: move(5), bowler: move(1))
        t.play(batter: move(2), bowler: move(2))
        XCTAssertEqual(t.result, .tie)
    }

    func testInningsEndsAfterAllBalls() {
        var s = MatchState(format: .quickBlitz, firstBatter: .p2)
        for _ in 0..<6 { s.play(batter: move(1), bowler: move(2)) }
        XCTAssertEqual(s.inningsNumber, 2)
        XCTAssertEqual(s.innings[0].runs, 6)
        XCTAssertEqual(s.current.batter, .p1)
    }

    func testDeterministicReplay() {
        // Both online clients must reach the same state from the same move list.
        let moves: [(Move, Move)] = [(move(6, power: true), move(2)), (move(3), .timeout), (move(4), move(4, power: true)),
                                     (move(1), move(5)), (move(5), move(5))]
        var a = MatchState(format: .classicShort, firstBatter: .p1)
        var b = MatchState(format: .classicShort, firstBatter: .p1)
        for (bat, bowl) in moves {
            a.play(batter: bat, bowler: bowl)
            b.play(batter: bat, bowler: bowl)
        }
        XCTAssertEqual(a, b)
    }

    func testRecentMovesExcludeTimeouts() {
        var s = MatchState(format: .classicLong, firstBatter: .p1)
        s.play(batter: move(1), bowler: move(6))
        s.play(batter: move(2), bowler: .timeout)
        s.play(batter: move(3), bowler: move(4))
        s.play(batter: move(5), bowler: move(2))
        XCTAssertEqual(s.recentMoves(of: .p2), [6, 4, 2])
        XCTAssertEqual(s.recentMoves(of: .p1), [2, 3, 5])
    }

    func testTossOutcome() {
        let toss = TossOutcome(caller: .p1, call: .odd, callerNumber: 3, otherNumber: 4)
        XCTAssertEqual(toss.parity, .odd)
        XCTAssertEqual(toss.winner, .p1)
        let toss2 = TossOutcome(caller: .p1, call: .odd, callerNumber: 3, otherNumber: 3)
        XCTAssertEqual(toss2.winner, .p2)
    }

    func testLegendAICountersFavouriteNumber() {
        let ai = TacticalAI(difficulty: .legend)
        var s = MatchState(format: .classicLong, firstBatter: .p1)
        // Player (p1) always bats 6.
        for _ in 0..<8 {
            let record = s.play(batter: move(6), bowler: move(1))!
            ai.observe(record, aiSide: .p2)
        }
        var hits = 0
        for _ in 0..<200 {
            let m = ai.move(for: s, aiSide: .p2)
            if MatchState.trapNumbers(for: m.number, yorker: m.power).contains(6) { hits += 1 }
        }
        XCTAssertGreaterThan(hits, 100, "Legend should usually bowl at the player's favourite number")
    }

    // MARK: History & profile helpers

    func testLegacyHistoryIsRenamedAndClassified() {
        let old = MatchSummary(opponent: "Legend AI", mode: "Tactical AI · Legend", outcome: .won,
                               myScore: "13/0", opponentScore: "12/1", detail: "Legend AI won by 2 runs")
        let migrated = old.migrated()
        XCTAssertEqual(migrated.opponent, "Legend")
        XCTAssertEqual(migrated.mode, "Solo · Legend")
        XCTAssertEqual(migrated.detail, "Legend won by 2 runs")
        XCTAssertEqual(migrated.resolvedKind, .solo)
        XCTAssertNil(migrated.format, "old records have no format")

        XCTAssertEqual(MatchSummary.kind(fromLegacyLabel: "Pass & Play"), .passAndPlay)
        XCTAssertEqual(MatchSummary.kind(fromLegacyLabel: "Friends Room"), .friends)
        XCTAssertEqual(MatchSummary.kind(fromLegacyLabel: "Quick Match"), .quick)
    }

    func testOldHistoryJSONStillDecodes() throws {
        let json = """
        [{"id":"\(UUID().uuidString)","date":0,"opponent":"Player 2","mode":"Pass & Play","outcome":"tied",
          "myScore":"0/1","opponentScore":"0/1","detail":"Match tied"}]
        """
        let decoded = try JSONDecoder().decode([MatchSummary].self, from: Data(json.utf8))
        XCTAssertEqual(decoded.first?.resolvedKind, .passAndPlay)
        XCTAssertFalse(decoded.first?.resolvedKind.countsTowardStats ?? true)
    }

    @MainActor
    func testDisplayNameSanitising() {
        XCTAssertEqual(ProfileStore.sanitizedName("  Big Hitter! "), "Big_Hitter")
        XCTAssertEqual(ProfileStore.sanitizedName("a😀b"), "ab")
        XCTAssertFalse(ProfileStore.nameLength.contains(ProfileStore.sanitizedName("ab").count))
    }

    func testFormatsAreDistinct() {
        XCTAssertEqual(Set(MatchFormat.all.map(\.title)).count, MatchFormat.all.count)
        XCTAssertLessThan(MatchFormat.quickBlitz.approxMinutes, MatchFormat.classicLong.approxMinutes)
        XCTAssertEqual(MatchKind.ai(.pro).mode, .solo)
        XCTAssertEqual(MatchKind.passAndPlay("A", "B").mode, .passAndPlay)
    }

    // MARK: Ball-by-ball history

    func testInningsDigestRecordsEveryBall() {
        var s = MatchState(format: .quickBlitz, firstBatter: .p1)
        _ = s.play(batter: move(6), bowler: move(2))
        _ = s.play(batter: move(4), bowler: .timeout)      // wide, re-bowled
        _ = s.play(batter: move(4), bowler: move(1))
        _ = s.play(batter: .timeout, bowler: move(3))      // dot
        _ = s.play(batter: move(2), bowler: move(2))       // out
        let digest = InningsDigest(innings: s.innings[0], batterName: "You", isMine: true)
        XCTAssertEqual(digest.balls, ["6", "wd", "4", "•", "W"])
        XCTAssertEqual(digest.score, "11/1")
        XCTAssertEqual(digest.runs, 11)
        XCTAssertEqual(digest.legalBalls, 4, "wides don't count as balls")
    }

    func testInningsDigestGroupsOversAroundWides() {
        let digest = InningsDigest(batter: "You", isMine: true, score: "30/1",
                                   balls: ["1", "wd", "2", "3", "4", "5", "6", "6", "W"])
        XCTAssertEqual(digest.overs, [["1", "wd", "2", "3", "4", "5", "6"], ["6", "W"]])
        XCTAssertEqual(InningsDigest(batter: "B", isMine: false, score: "0/0", balls: []).overs, [])
    }

    func testOlderHistoryHasNoScorecard() throws {
        let json = """
        [{"id":"\(UUID().uuidString)","date":0,"opponent":"Pro","mode":"Solo · Pro","outcome":"won",
          "myScore":"21/1","opponentScore":"7/1","detail":"You won by 14 runs","kind":"solo"}]
        """
        let decoded = try JSONDecoder().decode([MatchSummary].self, from: Data(json.utf8))
        XCTAssertNil(decoded.first?.innings)
        let digest = InningsDigest(batter: "You", isMine: true, score: "6/0", balls: ["6"])
        var summary = try XCTUnwrap(decoded.first)
        summary.innings = [digest]
        let roundTrip = try JSONDecoder().decode(MatchSummary.self, from: JSONEncoder().encode(summary))
        XCTAssertEqual(roundTrip.innings, [digest])
    }

    // MARK: Stand-in players and reactions

    @MainActor
    func testStandInLooksLikeAPlayer() {
        for _ in 0..<100 {
            let standIn = OnlineLobbyViewModel.makeStandIn(avoiding: "Rohan_45")
            XCTAssertNotEqual(standIn.name, "Rohan_45", "never shares your own name")
            XCTAssertEqual(ProfileStore.sanitizedName(standIn.name), standIn.name, "a name a real player could pick")
            XCTAssertTrue(ProfileStore.nameLength.contains(standIn.name.count))
            XCTAssertTrue((0..<PlayerProfile.avatarCount).contains(standIn.avatar))
        }
        for _ in 0..<200 {
            XCTAssertLessThan(MatchViewModel.humanThinkingDelay(), MatchViewModel.shotClock, "always picks inside the shot clock")
        }
    }

    @MainActor
    func testStandInMatchPresentsAsQuickMatch() {
        let opponent = StandInOpponent(name: "Ali_77", avatar: 3, difficulty: .pro)
        let vm = MatchViewModel(setup: MatchSetup(kind: .standIn(opponent), format: .quickBlitz))
        XCTAssertEqual(vm.mode, .quick)
        XCTAssertTrue(vm.looksOnline)
        XCTAssertFalse(vm.isOnline, "no network room behind it")
        XCTAssertEqual(vm.headerTitle, "vs Ali_77")
        XCTAssertEqual(vm.headerSubtitle, "Quick Match · Super Over")
        XCTAssertEqual(vm.historyLabel, "Quick Match")
        XCTAssertEqual(vm.avatar(.p2), 3)
        XCTAssertNil(vm.difficulty, "difficulty is never shown for a stand-in")
        XCTAssertTrue(vm.showsShotClock)
        XCTAssertEqual(vm.phase, .connecting)
        XCTAssertFalse(vm.canReact, "reactions open once the match starts")
    }

    func testReactionWireValuesAreStable() {
        // database.rules.json only accepts 0...7.
        XCTAssertEqual(Reaction.allCases.map(\.rawValue), Array(0...7))
        XCTAssertEqual(Reaction.fire.emoji, "🔥")
        XCTAssertTrue(Reaction.allCases.allSatisfy { !$0.comebacks.isEmpty })
    }

    func testServerRefusalIsNotShownAsOffline() {
        let refused = OnlineLobbyViewModel.connectionFailure("We couldn't create your room.", "permission denied")
        XCTAssertEqual(refused.kind, .server)
        XCTAssertFalse(refused.message.localizedCaseInsensitiveContains("internet connection"))
        let offline = OnlineLobbyViewModel.connectionFailure("We couldn't start matchmaking.", "The network connection was lost.")
        XCTAssertEqual(offline.kind, .offline)
        XCTAssertEqual(OnlineLobbyViewModel.failure(for: .roomNotFound(code: "123456")).kind, .room)
    }
}
