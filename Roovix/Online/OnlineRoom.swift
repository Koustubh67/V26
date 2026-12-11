import Foundation
import FirebaseDatabase

/// In-match sync for one room. Each "turn" (the toss, or delivery N) uses:
///
///   rooms/{id}/{turn}/locked/{uid} = true          ← public "I've locked in" flag
///   rooms/{id}/{turn}/moves/{uid}  = {n, p}        ← hidden pick
///
/// Security rules make a move readable only by its owner, or by the opponent once the
/// opponent's own move exists, and every node is write-once. That gives a fair simultaneous
/// lock-in with no Cloud Functions: you can't peek before committing, or change after.
@MainActor
final class OnlineRoom {
    let info: OnlineMatchInfo
    private let ref: DatabaseReference
    private var handles: [String: (DatabaseReference, DatabaseHandle)] = [:]
    private var retryCounts: [String: Int] = [:]
    private var closed = false

    init(info: OnlineMatchInfo) {
        self.info = info
        ref = FirebaseService.shared.root.child("rooms").child(info.roomId)
    }

    // MARK: Meta & presence

    func observeMeta(_ onChange: @escaping ([String: Any]?) -> Void) {
        let metaRef = ref.child("meta")
        let handle = metaRef.observe(.value, with: { snapshot in
            onChange(snapshot.value as? [String: Any])
        }, withCancel: { _ in
            onChange(nil)
        })
        handles["meta"] = (metaRef, handle)
    }

    func joinPresence() {
        let presence = ref.child("presence").child(info.myUid)
        presence.onDisconnectRemoveValue()
        presence.setValue(true)
    }

    // MARK: Turns

    private func turnRef(_ turn: String) -> DatabaseReference {
        turn == "toss" ? ref.child("toss") : ref.child("balls").child(turn)
    }

    func submit(turn: String, payload: [String: Any], completion: @escaping (Error?) -> Void) {
        let updates: [String: Any] = [
            "locked/\(info.myUid)": true,
            "moves/\(info.myUid)": payload,
        ]
        turnRef(turn).updateChildValues(updates) { error, _ in
            completion(error)
        }
    }

    func observeOpponentLocked(turn: String, _ onLocked: @escaping () -> Void) {
        let lockedRef = turnRef(turn).child("locked").child(info.opponentUid)
        let handle = lockedRef.observe(.value, with: { snapshot in
            if snapshot.exists() { onLocked() }
        }, withCancel: { _ in })
        handles["locked-\(turn)"] = (lockedRef, handle)
    }

    /// Only call after our own move for `turn` has been written (rules deny reads before that).
    func observeOpponentMove(turn: String, _ onMove: @escaping ([String: Any]) -> Void) {
        let key = "move-\(turn)"
        let moveRef = turnRef(turn).child("moves").child(info.opponentUid)
        let handle = moveRef.observe(.value, with: { snapshot in
            if let value = snapshot.value as? [String: Any] { onMove(value) }
        }, withCancel: { [weak self] _ in
            // Permission can briefly lag our own write; retry a few times.
            guard let self, !self.closed else { return }
            let attempts = (self.retryCounts[key] ?? 0) + 1
            self.retryCounts[key] = attempts
            guard attempts <= 5 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4 * Double(attempts)) { [weak self] in
                guard let self, !self.closed, self.handles[key] != nil else { return }
                self.observeOpponentMove(turn: turn, onMove)
            }
        })
        handles[key] = (moveRef, handle)
    }

    func stopObserving(turn: String) {
        for key in ["locked-\(turn)", "move-\(turn)"] {
            if let (observedRef, handle) = handles.removeValue(forKey: key) {
                observedRef.removeObserver(withHandle: handle)
            }
        }
    }

    // MARK: Toss decision

    func writeDecision(_ role: Role) {
        ref.child("toss/decision").setValue(["by": info.myUid, "choice": role.rawValue])
    }

    func observeDecision(_ onDecision: @escaping (String, Role) -> Void) {
        let decisionRef = ref.child("toss/decision")
        let handle = decisionRef.observe(.value, with: { snapshot in
            guard let value = snapshot.value as? [String: Any],
                  let by = value["by"] as? String,
                  let raw = value["choice"] as? String,
                  let role = Role(rawValue: raw) else { return }
            onDecision(by, role)
        }, withCancel: { _ in })
        handles["decision"] = (decisionRef, handle)
    }

    // MARK: Reactions
    //
    //   rooms/{id}/reactions/{uid} = {e: <Reaction raw value>, t: <server time>}
    //
    // Each player overwrites their own latest reaction; the rules allow one every 0.8 s.

    private var lastReactionTime: Double = 0

    func sendReaction(_ index: Int) {
        ref.child("reactions").child(info.myUid).setValue(["e": index, "t": ServerValue.timestamp()])
    }

    func observeReactions(_ onReaction: @escaping (Int) -> Void) {
        let reactionRef = ref.child("reactions").child(info.opponentUid)
        let handle = reactionRef.observe(.value, with: { [weak self] snapshot in
            guard let self,
                  let value = snapshot.value as? [String: Any],
                  let index = (value["e"] as? NSNumber)?.intValue,
                  let time = (value["t"] as? NSNumber)?.doubleValue,
                  time > self.lastReactionTime else { return }
            self.lastReactionTime = time
            // Skip a stale one left over from before we started watching.
            guard time > FirebaseService.shared.serverNowMs - 8000 else { return }
            onReaction(index)
        }, withCancel: { _ in })
        handles["reactions"] = (reactionRef, handle)
    }

    // MARK: Results

    func declareForfeit(loserUid: String) {
        ref.child("meta").updateChildValues(["forfeitUid": loserUid, "status": "finished"])
    }

    func markFinished() {
        ref.child("meta/status").setValue("finished")
    }

    /// Mirrors the score for spectators/debugging (host only; clients never read it back).
    func writeScore(_ state: MatchState) {
        let first = state.innings.first
        let second = state.innings.count > 1 ? state.innings[1] : nil
        ref.child("score").setValue([
            "innings1Runs": first?.runs ?? 0,
            "innings1Wickets": first?.wickets ?? 0,
            "innings2Runs": second?.runs ?? 0,
            "innings2Wickets": second?.wickets ?? 0,
            "ballsBowled": state.current.legalBalls,
            "currentInnings": state.inningsNumber,
            "battingUid": state.current.batter == .p1 ? info.hostUid : info.guestUid,
        ])
    }

    func close() {
        guard !closed else { return }
        closed = true
        for (_, (observedRef, handle)) in handles { observedRef.removeObserver(withHandle: handle) }
        handles.removeAll()
        let presence = ref.child("presence").child(info.myUid)
        presence.cancelDisconnectOperations()
        presence.removeValue()
    }
}
