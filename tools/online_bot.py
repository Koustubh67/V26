#!/usr/bin/env python3
"""Scripted online opponent for end-to-end tests against the LOCAL RTDB emulator only.

  python3 tools/online_bot.py quick           # waits in the quick-match queue, plays as guest
  python3 tools/online_bot.py host 654321     # hosts friends room 654321, plays as host

Every write goes through the same security rules as the app (database.rules.json).
"""
import base64
import json
import random
import sys
import time
import urllib.error
import urllib.request

HOST = "http://127.0.0.1:9000"
NS = "finger-cricket-d3e96-default-rtdb"
BOT = "bot-rival"
NAME = "RoboBowler"


def token(uid):
    def b64(obj):
        return base64.urlsafe_b64encode(json.dumps(obj).encode()).decode().rstrip("=")
    now = int(time.time())
    payload = {"sub": uid, "user_id": uid, "iat": now, "exp": now + 3600, "aud": "finger-cricket-d3e96",
               "iss": "https://securetoken.google.com/finger-cricket-d3e96",
               "firebase": {"sign_in_provider": "anonymous"}}
    return f"{b64({'alg': 'none', 'typ': 'JWT'})}.{b64(payload)}."


AUTH = token(BOT)


def call(method, path, body=None, auth=AUTH):
    url = f"{HOST}/{path}.json?ns={NS}&auth={auth}"
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(url, data=data, method=method, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            return resp.status, json.loads(resp.read() or b"null")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


def log(*args):
    print(time.strftime("%H:%M:%S"), *args, flush=True)


def poll(path, predicate, timeout=60, interval=0.3):
    end = time.time() + timeout
    while time.time() < end:
        status, value = call("GET", path)
        if status == 200 and predicate(value):
            return value
        time.sleep(interval)
    return None


def react(room, me, emoji_index):
    """Throws an emoji (Reaction raw value) at the app, through the same rules."""
    status, _ = call("PUT", f"rooms/{room}/reactions/{me}", {"e": emoji_index, "t": {".sv": "timestamp"}})
    log("reaction", emoji_index, status)


def play(room, me, opp, is_host):
    # Toss — host calls.
    n = random.randint(1, 6)
    payload = {"n": n, "call": "odd"} if is_host else {"n": n}
    status, body = call("PATCH", f"rooms/{room}/toss", {f"locked/{me}": True, f"moves/{me}": payload})
    log("toss submit", status, payload)
    theirs = poll(f"rooms/{room}/toss/moves/{opp}", lambda v: isinstance(v, dict), timeout=40)
    if theirs is None:
        log("FAIL: no toss move from app")
        return False
    host_move = payload if is_host else theirs
    total = n + theirs["n"]
    caller_wins = (total % 2 == 1) == (host_move.get("call", "odd") == "odd")
    winner = (me if is_host else opp) if caller_wins else (opp if is_host else me)
    log(f"toss: bot {n} + app {theirs['n']} = {total}, call {host_move.get('call')}, winner {'bot' if winner == me else 'app'}")
    if winner == me:
        choice = random.choice(["bat", "bowl"])
        status, _ = call("PUT", f"rooms/{room}/toss/decision", {"by": me, "choice": choice})
        log("bot decided", choice, status)
    react(room, me, 1)  # 🔥

    # Deliveries until the app marks the match finished.
    d = 0
    power_used_at = random.randint(0, 3)
    while d < 80:
        status, meta = call("GET", f"rooms/{room}/meta")
        if isinstance(meta, dict) and (meta.get("status") == "finished" or meta.get("forfeitUid")):
            log(f"match finished after {d} deliveries; meta.forfeitUid={meta.get('forfeitUid')}")
            return True
        move = {"n": random.randint(1, 6), "p": d == power_used_at}
        status, _ = call("PATCH", f"rooms/{room}/balls/{d}", {f"locked/{me}": True, f"moves/{me}": move})
        theirs = poll(f"rooms/{room}/balls/{d}/moves/{opp}", lambda v: isinstance(v, dict), timeout=25)
        if theirs is None:
            meta = call("GET", f"rooms/{room}/meta")[1]
            if isinstance(meta, dict) and meta.get("status") == "finished":
                log(f"match finished after {d} deliveries")
                return True
            log(f"FAIL: app never answered delivery {d}")
            return False
        log(f"ball {d}: bot {move} vs app {theirs}")
        if d == 1:
            react(room, me, 2)  # 😎
        d += 1
    return False


def quick():
    call("DELETE", "", auth="owner")
    entry = f"matchmaking_queue/{BOT}"
    status, _ = call("PUT", entry, {"status": "waiting", "ts": time.time() * 1000, "name": NAME, "avatar": 3})
    log("queued", status)
    deadline = time.time() + 240
    last_refresh = time.time()
    while time.time() < deadline:
        status, value = call("GET", entry)
        if isinstance(value, dict) and value.get("status") == "matched":
            room, host = value["roomId"], value["hostUid"]
            log("matched with", value.get("hostName"), "room", room)
            call("DELETE", entry)
            meta = poll(f"rooms/{room}/meta", lambda v: isinstance(v, dict) and v.get("guestUid") == BOT, timeout=20)
            if meta is None:
                log("FAIL: room never created")
                return False
            return play(room, BOT, host, is_host=False)
        if time.time() - last_refresh > 15:
            call("PATCH", entry, {"ts": time.time() * 1000})
            last_refresh = time.time()
        time.sleep(0.4)
    log("FAIL: never matched")
    return False


def host(code):
    call("DELETE", "", auth="owner")
    meta = {"hostUid": BOT, "hostName": NAME, "hostAvatar": 3, "overs": 1, "wickets": 1,
            "status": "waiting", "kind": "friends", "createdAt": {".sv": "timestamp"}}
    status, body = call("PUT", f"rooms/{code}", {"meta": meta})
    log("room created", code, status, body if status != 200 else "")
    joined = poll(f"rooms/{code}/meta", lambda v: isinstance(v, dict) and v.get("guestUid"), timeout=240, interval=0.4)
    if joined is None:
        log("FAIL: nobody joined")
        return False
    log("guest joined:", joined.get("guestName"))
    return play(code, BOT, joined["guestUid"], is_host=True)


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "quick"
    ok = quick() if mode == "quick" else host(sys.argv[2] if len(sys.argv) > 2 else "654321")
    log("BOT RESULT:", "OK" if ok else "FAILED")
    sys.exit(0 if ok else 1)
