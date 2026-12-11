import Foundation
import FirebaseDatabase

/// Realtime Database I/O for the pre-match lobby: the quick-match queue and private friends
/// rooms. Everything runs client-side (no Cloud Functions); `database.rules.json` keeps it honest.
///
/// One instance serves one lobby attempt. It delivers exactly one outcome through the
/// completion handler, then detaches every observer it attached. `cancel()` backs out early.
@MainActor
final class MatchmakingService {
    typealias Completion = (Result<OnlineMatchInfo, MatchmakingError>) -> Void

    static let staleQueueMs: Double = 45_000
    private static let roomCodeAttempts = 5

    private let root: DatabaseReference
    private var observers: [(DatabaseReference, DatabaseHandle)] = []
    private var queueEntryRef: DatabaseReference?
    private var hostedRoomRef: DatabaseReference?
    private var active = true

    init(root: DatabaseReference) {
        self.root = root
    }

    // MARK: Quick match

    /// Atomically pairs us with the oldest fresh waiting player (we then host the room) or
    /// queues us until someone else pairs with us (we then join as guest).
    func findQuickMatch(me: LobbyPlayer, nowMs: Double, completion: @escaping Completion) {
        let queueRef = root.child("matchmaking_queue")
        let roomRef = root.child("rooms").childByAutoId()
        let roomId = roomRef.key ?? UUID().uuidString

        QueueTransaction.run(queueRef: queueRef, me: me, roomId: roomId, nowMs: nowMs, staleMs: Self.staleQueueMs) { [weak self] result in
            guard let self, self.active else { return }
            switch result {
            case let .failure(error):
                self.finish(.failure(.queueUnavailable(reason: error.localizedDescription)), completion)
            case let .success(opponent?):
                self.createQuickRoom(roomRef: roomRef, roomId: roomId, me: me, opponent: opponent, completion: completion)
            case .success(nil):
                self.waitInQueue(queueRef: queueRef, me: me, completion: completion)
            }
        }
    }

    /// Keeps our queue entry fresh so other players don't treat it as stale.
    func refreshQueueEntry(nowMs: Double) {
        queueEntryRef?.child("ts").setValue(nowMs)
    }

    private func createQuickRoom(roomRef: DatabaseReference, roomId: String, me: LobbyPlayer, opponent: LobbyPlayer,
                                 completion: @escaping Completion) {
        let format = MatchFormat.quickBlitz
        let meta: [String: Any] = [
            "hostUid": me.uid, "hostName": me.name, "hostAvatar": me.avatar,
            "guestUid": opponent.uid, "guestName": opponent.name, "guestAvatar": opponent.avatar,
            "overs": format.overs, "wickets": format.wickets,
            "status": "active", "kind": "quick",
            "createdAt": ServerValue.timestamp(),
        ]
        roomRef.setValue(["meta": meta]) { [weak self] error, _ in
            guard let self, self.active else { return }
            if let error {
                self.finish(.failure(.roomCreationFailed(reason: error.localizedDescription)), completion)
                return
            }
            self.finish(.success(OnlineMatchInfo(
                roomId: roomId, isHost: true, myUid: me.uid, myName: me.name,
                opponentUid: opponent.uid, opponentName: opponent.name, opponentAvatar: opponent.avatar,
                format: format, isPrivate: false
            )), completion)
        }
    }

    private func waitInQueue(queueRef: DatabaseReference, me: LobbyPlayer, completion: @escaping Completion) {
        let entry = queueRef.child(me.uid)
        queueEntryRef = entry
        entry.onDisconnectRemoveValue()
        let handle = entry.observe(.value, with: { [weak self] snapshot in
            guard let self, self.active,
                  let value = snapshot.value as? [String: Any],
                  value["status"] as? String == "matched",
                  let roomId = value["roomId"] as? String,
                  let hostUid = value["hostUid"] as? String else { return }
            entry.cancelDisconnectOperations()
            entry.removeValue()
            self.queueEntryRef = nil
            self.finish(.success(OnlineMatchInfo(
                roomId: roomId, isHost: false, myUid: me.uid, myName: me.name,
                opponentUid: hostUid,
                opponentName: value["hostName"] as? String ?? "Rival",
                opponentAvatar: value["hostAvatar"] as? Int ?? 0,
                format: .quickBlitz, isPrivate: false
            )), completion)
        }, withCancel: { [weak self] error in
            self?.finish(.failure(.queueLost(reason: error.localizedDescription)), completion)
        })
        observers.append((entry, handle))
    }

    // MARK: Friends rooms

    /// Claims a free 6-digit room code, reports it through `onCodeReady`, then waits for a guest.
    func hostRoom(me: LobbyPlayer, format: MatchFormat, onCodeReady: @escaping (String) -> Void,
                  completion: @escaping Completion) {
        createRoom(me: me, format: format, attempt: 0, onCodeReady: onCodeReady, completion: completion)
    }

    private func createRoom(me: LobbyPlayer, format: MatchFormat, attempt: Int,
                            onCodeReady: @escaping (String) -> Void, completion: @escaping Completion) {
        let code = String(Int.random(in: 100_000...999_999))
        let ref = root.child("rooms").child(code)
        let meta: [String: Any] = [
            "hostUid": me.uid, "hostName": me.name, "hostAvatar": me.avatar,
            "overs": format.overs, "wickets": format.wickets,
            "status": "waiting", "kind": "friends",
            "createdAt": ServerValue.timestamp(),
        ]
        // Security rules only allow creating a room code that is free (or long abandoned),
        // so a permission error here just means "code taken": try another.
        ref.setValue(["meta": meta]) { [weak self] error, _ in
            guard let self else { return }
            guard self.active else {
                // Cancelled while the write was in flight: don't leave an orphaned room behind.
                if error == nil { ref.removeValue() }
                return
            }
            if let error {
                if attempt + 1 < Self.roomCodeAttempts {
                    self.createRoom(me: me, format: format, attempt: attempt + 1, onCodeReady: onCodeReady, completion: completion)
                } else {
                    self.finish(.failure(.roomCreationFailed(reason: error.localizedDescription)), completion)
                }
                return
            }
            self.hostedRoomRef = ref
            ref.onDisconnectRemoveValue()
            onCodeReady(code)
            self.observeGuest(ref: ref, code: code, me: me, format: format, completion: completion)
        }
    }

    private func observeGuest(ref: DatabaseReference, code: String, me: LobbyPlayer, format: MatchFormat,
                              completion: @escaping Completion) {
        let metaRef = ref.child("meta")
        let handle = metaRef.observe(.value, with: { [weak self] snapshot in
            guard let self, self.active,
                  let meta = snapshot.value as? [String: Any],
                  let guestUid = meta["guestUid"] as? String else { return }
            ref.cancelDisconnectOperations()
            self.hostedRoomRef = nil
            self.finish(.success(OnlineMatchInfo(
                roomId: code, isHost: true, myUid: me.uid, myName: me.name,
                opponentUid: guestUid,
                opponentName: meta["guestName"] as? String ?? "Friend",
                opponentAvatar: meta["guestAvatar"] as? Int ?? 0,
                format: format, isPrivate: true
            )), completion)
        }, withCancel: { [weak self] error in
            self?.finish(.failure(.roomLost(reason: error.localizedDescription)), completion)
        })
        observers.append((metaRef, handle))
    }

    /// Joins friends room `code` (already normalised to 6 digits) as the guest.
    func joinRoom(code: String, me: LobbyPlayer, completion: @escaping Completion) {
        let metaRef = root.child("rooms").child(code).child("meta")
        metaRef.getData { [weak self] error, snapshot in
            DispatchQueue.main.async {
                guard let self, self.active else { return }
                if let error {
                    self.finish(.failure(.roomUnreachable(code: code, reason: error.localizedDescription)), completion)
                    return
                }
                guard let meta = snapshot?.value as? [String: Any],
                      let hostUid = meta["hostUid"] as? String else {
                    self.finish(.failure(.roomNotFound(code: code)), completion)
                    return
                }
                if hostUid == me.uid {
                    self.finish(.failure(.ownRoom), completion)
                    return
                }
                if let guest = meta["guestUid"] as? String, guest != me.uid {
                    self.finish(.failure(.roomFull(code: code)), completion)
                    return
                }
                if meta["status"] as? String != "waiting", meta["guestUid"] as? String != me.uid {
                    self.finish(.failure(.matchFinished), completion)
                    return
                }
                self.claimGuestSeat(metaRef: metaRef, code: code, me: me, completion: completion)
            }
        }
    }

    private func claimGuestSeat(metaRef: DatabaseReference, code: String, me: LobbyPlayer, completion: @escaping Completion) {
        JoinTransaction.run(metaRef: metaRef, code: code, me: me) { [weak self] result in
            guard let self, self.active else { return }
            switch result {
            case let .failure(error):
                self.finish(.failure(error), completion)
            case let .success(meta):
                let overs = meta["overs"] as? Int ?? 1
                let wickets = meta["wickets"] as? Int ?? 1
                self.finish(.success(OnlineMatchInfo(
                    roomId: code, isHost: false, myUid: me.uid, myName: me.name,
                    opponentUid: meta["hostUid"] as? String ?? "",
                    opponentName: meta["hostName"] as? String ?? "Host",
                    opponentAvatar: meta["hostAvatar"] as? Int ?? 0,
                    format: MatchFormat(overs: overs, wickets: wickets), isPrivate: true
                )), completion)
            }
        }
    }

    // MARK: Teardown

    /// Backs out before a match starts: leaves the queue / deletes our unclaimed room.
    /// Does nothing once an outcome has been delivered.
    func cancel() {
        guard active else { return }
        active = false
        detach()
        withdraw()
    }

    /// Delivers the single outcome of this attempt and detaches every observer.
    private func finish(_ result: Result<OnlineMatchInfo, MatchmakingError>, _ completion: Completion) {
        guard active else { return }
        active = false
        detach()
        if case .failure = result { withdraw() }
        completion(result)
    }

    private func detach() {
        for (ref, handle) in observers { ref.removeObserver(withHandle: handle) }
        observers.removeAll()
    }

    private func withdraw() {
        if let queueEntryRef {
            queueEntryRef.cancelDisconnectOperations()
            queueEntryRef.removeValue()
        }
        if let hostedRoomRef {
            hostedRoomRef.cancelDisconnectOperations()
            hostedRoomRef.removeValue()
        }
        queueEntryRef = nil
        hostedRoomRef = nil
    }
}

// MARK: - Transactions (run on Firebase's internal queue, so keep them actor-free)

final class Box<T> {
    var value: T
    init(_ value: T) { self.value = value }
}

enum QueueTransaction {
    struct Aborted: LocalizedError {
        var errorDescription: String? { "The matchmaking queue was busy. Please try again." }
    }

    /// Atomically either pairs with the oldest fresh waiting player (marking their entry as
    /// matched with our room id) or adds us to the queue. Serialising on the whole queue node
    /// avoids double-matching without a server.
    static func run(queueRef: DatabaseReference, me: LobbyPlayer, roomId: String, nowMs: Double, staleMs: Double,
                    completion: @escaping (Result<LobbyPlayer?, Error>) -> Void) {
        let paired = Box<LobbyPlayer?>(nil)
        queueRef.runTransactionBlock({ data in
            paired.value = nil
            var queue = (data.value as? [String: Any]) ?? [:]

            let candidates = queue.compactMap { key, value -> (String, [String: Any], Double)? in
                guard key != me.uid,
                      let entry = value as? [String: Any],
                      entry["status"] as? String == "waiting",
                      let ts = (entry["ts"] as? NSNumber)?.doubleValue,
                      nowMs - ts < staleMs else { return nil }
                return (key, entry, ts)
            }.sorted { $0.2 < $1.2 }

            if let (uid, entry, _) = candidates.first {
                var claimed = entry
                claimed["status"] = "matched"
                claimed["roomId"] = roomId
                claimed["hostUid"] = me.uid
                claimed["hostName"] = me.name
                claimed["hostAvatar"] = me.avatar
                queue[uid] = claimed
                queue[me.uid] = nil
                paired.value = LobbyPlayer(
                    uid: uid,
                    name: entry["name"] as? String ?? "Rival",
                    avatar: (entry["avatar"] as? NSNumber)?.intValue ?? 0
                )
            } else {
                queue[me.uid] = ["status": "waiting", "ts": nowMs, "name": me.name, "avatar": me.avatar]
            }

            // Garbage-collect long-dead entries left by crashed clients.
            for (key, value) in queue where key != me.uid {
                if let entry = value as? [String: Any],
                   let ts = (entry["ts"] as? NSNumber)?.doubleValue,
                   nowMs - ts > staleMs * 4 {
                    queue[key] = nil
                }
            }

            data.value = queue.isEmpty ? nil : queue
            return TransactionResult.success(withValue: data)
        }, andCompletionBlock: { error, committed, _ in
            if let error {
                completion(.failure(error))
            } else if !committed {
                completion(.failure(Aborted()))
            } else {
                completion(.success(paired.value))
            }
        }, withLocalEvents: false)
    }
}

enum JoinTransaction {
    /// Atomically claims the guest seat of a waiting room.
    static func run(metaRef: DatabaseReference, code: String, me: LobbyPlayer,
                    completion: @escaping (Result<[String: Any], MatchmakingError>) -> Void) {
        let rejection = Box<MatchmakingError?>(nil)
        metaRef.runTransactionBlock({ data in
            rejection.value = nil
            guard var meta = data.value as? [String: Any] else {
                // Local cache may be empty on the first pass; the server value will retry us.
                return TransactionResult.success(withValue: data)
            }
            if let guest = meta["guestUid"] as? String, guest != me.uid {
                rejection.value = .roomFull(code: code)
                return TransactionResult.abort()
            }
            if meta["status"] as? String != "waiting", meta["guestUid"] as? String != me.uid {
                rejection.value = .matchStarted
                return TransactionResult.abort()
            }
            meta["guestUid"] = me.uid
            meta["guestName"] = me.name
            meta["guestAvatar"] = me.avatar
            meta["status"] = "active"
            data.value = meta
            return TransactionResult.success(withValue: data)
        }, andCompletionBlock: { error, committed, snapshot in
            if let rejection = rejection.value {
                completion(.failure(rejection))
            } else if let error {
                completion(.failure(.joinFailed(reason: error.localizedDescription)))
            } else if committed, let meta = snapshot?.value as? [String: Any], meta["guestUid"] as? String == me.uid {
                completion(.success(meta))
            } else {
                completion(.failure(.roomGone))
            }
        }, withLocalEvents: false)
    }
}
