#!/usr/bin/env python3
"""Exercise database.rules.json against the local RTDB emulator (never production).

Usage: firebase emulators:start --only database --project finger-cricket-d3e96   (any project id works)
       python3 tools/test_rules.py

The script loads ../database.rules.json into its own emulator namespace and wipes that namespace
first, so runs are repeatable and independent of the app's namespace.
"""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.request

HOST = "http://127.0.0.1:9000"
NS = "demo-hc-default-rtdb"
failures = 0


def token(uid):
    def b64(obj):
        return base64.urlsafe_b64encode(json.dumps(obj).encode()).decode().rstrip("=")
    now = int(time.time())
    payload = {"sub": uid, "user_id": uid, "iat": now, "exp": now + 3600, "aud": "demo-hc",
               "iss": "https://securetoken.google.com/demo-hc", "firebase": {"sign_in_provider": "anonymous"}}
    return f"{b64({'alg': 'none', 'typ': 'JWT'})}.{b64(payload)}."


def call(method, path, uid=None, body=None):
    url = f"{HOST}/{path}.json?ns={NS}"
    if uid:
        url += f"&auth={token(uid)}"
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(url, data=data, method=method, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as resp:
            return resp.status, json.loads(resp.read() or b"null")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


def expect(name, ok_expected, result):
    global failures
    status, _ = result
    ok = status == 200
    mark = "PASS" if ok == ok_expected else "FAIL"
    if ok != ok_expected:
        failures += 1
    print(f"[{mark}] {name}: HTTP {status} (expected {'allow' if ok_expected else 'deny'})")


SERVER_TS = {".sv": "timestamp"}

def admin(method, path, body: bytes | None = None):
    """Emulator-only admin access ("Bearer owner") that bypasses security rules."""
    req = urllib.request.Request(f"{HOST}/{path}.json?ns={NS}", data=body, method=method,
                                 headers={"Authorization": "Bearer owner"})
    with urllib.request.urlopen(req) as resp:
        return resp.status


# Reset: load the rules under test and start from an empty namespace.
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "database.rules.json"), "rb") as f:
    admin("PUT", ".settings/rules", f.read())
admin("DELETE", "")

# Users
expect("A writes own profile", True, call("PUT", "users/A", "A", {"displayName": "Striker_1", "avatarId": 0, "createdAt": 1, "stats": {"wins": 0}}))
expect("B reads A's profile", False, call("GET", "users/A", "B"))
expect("A writes bad name", False, call("PUT", "users/A", "A", {"displayName": "x", "avatarId": 0, "stats": {}}))
expect("unauthenticated read", False, call("GET", "users/A"))

# Presence / status
expect("A sets status", True, call("PUT", "status/A", "A", {"online": True}))
expect("B reads status list", True, call("GET", "status", "B"))
expect("B writes A's status", False, call("PUT", "status/A", "B", {"online": False}))

# Queue (transaction writes whole node)
expect("A writes queue", True, call("PUT", "matchmaking_queue", "A", {"A": {"status": "waiting", "ts": 1}}))
expect("B writes invalid entry", False, call("PUT", "matchmaking_queue", "B", {"B": {"status": "hacked", "ts": 1}}))

# Delete My Data: one atomic multi-path write that nulls everything the user owns
expect("B deletes A's data", False, call("PATCH", "", "B", {"users/A": None, "status/A": None}))
expect("A deletes own data (atomic)", True, call("PATCH", "", "A", {"users/A": None, "status/A": None, "matchmaking_queue/A": None}))
status, body = call("GET", "users/A", "A")
expect("A's profile is gone", True, (status if body is None else 500, body))

# Rooms
room = "rooms/123456"
meta = {"hostUid": "A", "hostName": "Alpha", "overs": 1, "wickets": 1, "status": "waiting", "createdAt": SERVER_TS}
expect("A creates room", True, call("PUT", room, "A", {"meta": meta}))
expect("B overwrites existing room", False, call("PUT", room, "B", {"meta": {**meta, "hostUid": "B"}}))
expect("C reads meta (join lookup)", True, call("GET", f"{room}/meta", "C"))
expect("C reads whole room", False, call("GET", room, "C"))

joined = {**meta, "guestUid": "B", "guestName": "Bravo", "status": "active"}
expect("B joins as guest", True, call("PUT", f"{room}/meta", "B", joined))
expect("C steals guest seat", False, call("PUT", f"{room}/meta", "C", {**joined, "guestUid": "C"}))
expect("B changes hostUid", False, call("PATCH", f"{room}/meta", "B", {"hostUid": "B"}))

expect("A presence", True, call("PUT", f"{room}/presence/A", "A", True))
expect("C presence", False, call("PUT", f"{room}/presence/C", "C", True))

# Toss
expect("A submits toss", True, call("PATCH", f"{room}/toss", "A", {"locked/A": True, "moves/A": {"n": 3, "call": "odd"}}))
expect("B peeks A's toss before moving", False, call("GET", f"{room}/toss/moves/A", "B"))
expect("B sees A locked", True, call("GET", f"{room}/toss/locked", "B"))
expect("B submits toss", True, call("PATCH", f"{room}/toss", "B", {"locked/B": True, "moves/B": {"n": 4}}))
expect("B reads A's toss after moving", True, call("GET", f"{room}/toss/moves/A", "B"))
expect("A writes decision", True, call("PUT", f"{room}/toss/decision", "A", {"by": "A", "choice": "bat"}))
expect("B overwrites decision", False, call("PUT", f"{room}/toss/decision", "B", {"by": "B", "choice": "bowl"}))

# Deliveries
expect("A locks ball 0", True, call("PATCH", f"{room}/balls/0", "A", {"locked/A": True, "moves/A": {"n": 6, "p": True}}))
expect("B peeks ball 0", False, call("GET", f"{room}/balls/0/moves/A", "B"))
expect("A changes ball 0", False, call("PUT", f"{room}/balls/0/moves/A", "A", {"n": 1, "p": False}))
expect("A writes B's move", False, call("PUT", f"{room}/balls/0/moves/B", "A", {"n": 1}))
expect("B invalid number", False, call("PATCH", f"{room}/balls/0", "B", {"locked/B": True, "moves/B": {"n": 9}}))
expect("B locks ball 0", True, call("PATCH", f"{room}/balls/0", "B", {"locked/B": True, "moves/B": {"n": 2, "p": False}}))
expect("B reads A's ball 0", True, call("GET", f"{room}/balls/0/moves/A", "B"))
expect("A reads B's ball 0", True, call("GET", f"{room}/balls/0/moves/B", "A"))
expect("C reads ball 0 locks", False, call("GET", f"{room}/balls/0/locked", "C"))

# Emoji reactions
expect("A sends a reaction", True, call("PUT", f"{room}/reactions/A", "A", {"e": 1, "t": SERVER_TS}))
expect("A spams a second reaction at once", False, call("PUT", f"{room}/reactions/A", "A", {"e": 2, "t": SERVER_TS}))
expect("B reads A's reaction", True, call("GET", f"{room}/reactions/A", "B"))
expect("C reads reactions", False, call("GET", f"{room}/reactions", "C"))
expect("C reacts in someone else's room", False, call("PUT", f"{room}/reactions/C", "C", {"e": 0, "t": SERVER_TS}))
expect("A writes B's reaction", False, call("PUT", f"{room}/reactions/B", "A", {"e": 0, "t": SERVER_TS}))
expect("B sends unknown emoji", False, call("PUT", f"{room}/reactions/B", "B", {"e": 12, "t": SERVER_TS}))
expect("B fakes the time", False, call("PUT", f"{room}/reactions/B", "B", {"e": 0, "t": 1}))
expect("B sends a reaction", True, call("PUT", f"{room}/reactions/B", "B", {"e": 0, "t": SERVER_TS}))

# Score / finish
expect("host writes score", True, call("PUT", f"{room}/score", "A", {"innings1Runs": 12}))
expect("guest writes score", False, call("PUT", f"{room}/score", "B", {"innings1Runs": 99}))
expect("guest forfeits host", True, call("PATCH", f"{room}/meta", "B", {"forfeitUid": "A", "status": "finished"}))
expect("C deletes room", False, call("DELETE", room, "C"))
expect("B deletes room", True, call("DELETE", room, "B"))

# Quick-match room under a push id with guest preset
qroom = "rooms/-Nquick"
expect("host creates quick room", True, call("PUT", qroom, "A", {"meta": {**joined, "status": "active", "createdAt": SERVER_TS}}))
expect("guest presence in quick room", True, call("PUT", f"{qroom}/presence/B", "B", True))

print(f"\n{'ALL RULE CHECKS PASSED' if failures == 0 else f'{failures} RULE CHECK(S) FAILED'}")
sys.exit(1 if failures else 0)
