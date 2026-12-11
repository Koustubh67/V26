# Hand Cricket Pro

Native iOS (SwiftUI) take on the playground "finger cricket" game, built from
[`gemini-code-1796891487156.md`](gemini-code-1796891487156.md) (the PRD). Modes:

| Mode | Where it runs |
| --- | --- |
| **Quick Match**: Super Over (1 over, 1 wicket), live matchmaking. If nobody else is searching after 9–14 s, a stand-in player (the computer, with human-like timing) takes the match. | Firebase Realtime Database (stand-in plays on the device) |
| **Friends**: private room, 6-digit code or `handcricket://join/123456` link, choice of match length | Firebase Realtime Database |
| **Solo**: Rookie / Pro / Legend computer opponents (Legend learns your patterns) | Offline |
| **Pass & Play**: two players on one iPhone, with a cover screen between turns | Offline |

Match lengths: **Super Over** (1 over, 1 wicket), **Classic** (2 overs, 2 wickets), **Long Game** (5 overs, 3 wickets).

The app has three tabs: **Play** (Quick Match plus the other modes, form guide, recent matches),
**Matches** (full history with a filter per mode; every match shows its balls, e.g. 6 · 4 · 1 · W,
and opens a full over-by-over scorecard) and **Profile** (name and avatar, career stats,
settings, Delete My Data). The ⓘ buttons open How to Play. In online matches (and stand-in Quick
Matches) players can throw emoji at each other from the smiley button.

The backend is **only Firebase Realtime Database plus Anonymous Auth**, with **Remote Config**
for the optional company page shown after the splash. There are no Cloud Functions, Firestore or
other servers. Every online rule that the PRD gave to Cloud Functions is
handled by the deterministic client engine and `database.rules.json` instead (see
[Online design](#online-design-without-a-server)).

---

## Requirements

- Xcode **16.4**, iOS **16+**
- Firebase iOS SDK **12.x** via Swift Package Manager (`project.yml` pins `from: 12.0.0`, which
  resolves below 13). Firebase 13 needs Swift 6.2 / Xcode 26, so don't bump it on Xcode 16.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), only if you change `project.yml` or add/move files
- For the backend tools: Firebase CLI, Java 21 (`brew install openjdk@21`), Python 3

## Getting started

1. Open `HandCricket.xcodeproj`, select the **HandCricket** target → *Signing & Capabilities*, and set
   your team. The bundle id is `com.zapp.testbuild`, matching `GoogleService-Info.plist`.
2. Run on a simulator or device. Offline modes work immediately.
3. Online modes need the security rules in `database.rules.json` (deployed to
   `finger-cricket-d3e96` on 2026-12-10). Re-deploy after changing them:

   ```sh
   firebase deploy --only database --project finger-cricket-d3e96
   ```

### Firebase project checklist (`finger-cricket-d3e96`)

- **Authentication → Anonymous**: enabled (verified working).
- **Realtime Database**: `https://finger-cricket-d3e96-default-rtdb.firebaseio.com`. The downloaded
  `GoogleService-Info.plist` had no `DATABASE_URL`, so it was added to the copy in
  `HandCricket/Resources/`. `FirebaseService` also falls back to this URL.
- Accounts are anonymous only (no Sign in with Apple). Stats live on the device and are mirrored to
  `users/{uid}`; deleting the app starts a new anonymous player.
- **Remote Config → company page.** Launch order: splash → company page (only if switched on) →
  onboarding or the Play tab. The page has back / forward / home / reload and a **Continue** button
  into the game. A parameter's default value applies in every country. Only `Portal` exists in the
  console so far; the others are optional and fall back to the app's built-in values:

  | Key | Type | Value |
  | --- | --- | --- |
  | `Portal` | Boolean | `true` shows the page; the app's default is `false` (skip it) |
  | `portal_url` | String | `https://` address; anything else is ignored. Built-in default: `https://roovix-app.xyz/privacy-gdpr/` |
  | `portal_title` | String | Header title (optional; defaults to the domain) |
  | `portal_allowed_host` | String | Domain kept in the app (optional; defaults to the URL's domain). Other links open in Safari |

  The splash waits up to 4 s for the latest values; if it's slower or offline, the values from the
  last launch are used. A fresh install has no earlier values, so its first launch may wait up to
  10 s (its first fetch also registers the install with Firebase). Release builds re-fetch at most every 15 minutes, so a change in the console
  reaches players on their next launch after that.

> If you regenerate the project (`xcodegen generate`), the signing team in `project.yml` is empty,
> so set it again in Xcode or add `DEVELOPMENT_TEAM` to `project.yml`.

---

## Architecture (MVVM)

```
HandCricket/
├── App/          AppState (root coordinator: stage, tabs, sheets, full-screen flows, deep links)
├── Game/         Pure domain model, no UI or Firebase
│   ├── GameRules.swift    MatchState: deterministic rules engine (runs, wickets, wides, powers, forfeits)
│   ├── TacticalAI.swift   Rookie / Pro / Legend opponent (shown to players as "Solo")
│   └── MatchSetup.swift   MatchKind, MatchMode (quick / friends / solo / passAndPlay), MatchSetup
├── Online/       Firebase services (the only code that imports Firebase)
│   ├── FirebaseService.swift      anonymous auth, presence, profile sync state, Delete My Data
│   ├── MatchmakingService.swift   quick-match queue + friends rooms (RTDB transactions)
│   ├── OnlineRoom.swift           in-match sync: locked moves, toss, decisions, forfeits
│   ├── RemoteConfigService.swift  Remote Config: company page settings (PortalConfig)
│   └── OnlineModels.swift         OnlineMatchInfo, OnlineFlow, MatchmakingError
├── Core/         Shared stores and device services: ProfileStore, AppSettings, Haptics, SoundEngine,
│                 Theme (design tokens, buttons, cards, motion helpers)
├── ViewModels/   One per screen that has state or logic
│   ├── MatchViewModel.swift          turn flow, timers, AI, pass-device shield, online sync
│   ├── OnlineLobbyViewModel.swift    search / host / join state machine and wording
│   ├── PortalViewModel.swift         company page: web navigation state, in-app domain rule
│   ├── HomeViewModel.swift           Play tab
│   ├── MatchesViewModel.swift        Matches tab (history, filters, record)
│   └── ProfileViewModel.swift        Profile tab, edit-profile draft, Delete My Data
└── Views/        SwiftUI only: render view-model state and forward user intents
    ├── Components/   ModeStyle (each mode's colour + icon), AvatarView, MatchRow, Confetti, HandGlyph
    ├── Screens/      Splash, PortalView (company page + Continue), MainTabView (floating tab bar), Play,
    │                 Matches, Profile, HowToPlay, setup sheets, lobby
    └── Match/        MatchView, TossView, ResultOverlay
```

Rules of the road:

- **Views** never touch Firebase, `ProfileStore` or `AppSettings` directly. They bind to a view
  model (or `AppState` for navigation). The only service calls in views are UI feedback such as
  tap haptics and the splash sound.
- **View models** own screen state and call services. They never import Firebase.
- **Services** (`Online/`) own all Realtime Database references, observers and transactions.
- **Game** is pure Swift and fully unit-tested. Both online clients replay the same moves through
  `MatchState`, so they always agree on the score.

---

## Online design without a server

### Database layout

```
users/{uid}                 profile + career stats (owner read/write only)
status/{uid}                online presence (onDisconnect cleanup)
matchmaking_queue/{uid}     { status: waiting|matched, ts, name, avatar, roomId?, hostUid?, ... }
rooms/{roomId}/
  meta                      hostUid, guestUid, names, overs, wickets, status, kind, createdAt, forfeitUid?
  presence/{uid}
  score                     host-written summary
  toss/locked/{uid}, toss/moves/{uid}, toss/decision
  balls/{n}/locked/{uid}, balls/{n}/moves/{uid}   { n: 0–6, p: powerUsed }
```

### How the PRD's server responsibilities are covered

| PRD (Cloud Functions) | Here |
| --- | --- |
| Matchmaking | One RTDB **transaction on the whole queue node** either claims the oldest fresh waiting player (and creates the room as host) or enqueues you. Stale entries (no heartbeat for 45 s) are skipped and garbage-collected. |
| Room codes | The rules only allow creating `rooms/{code}` if it is free (or abandoned for more than 2 h). A permission error means "code taken", so the client retries with a new code. |
| Simultaneous lock-in / anti-cheat | Each move is **write-once**, and `moves/{uid}` is readable by the opponent **only after the opponent has written their own move**. Nobody can peek first or change a move after seeing the other one. |
| Result calculation | Both clients run the identical deterministic `MatchState` on the same move log. |
| Timeouts | A missed shot clock submits `n: 0` (wide for the bowler, dot ball for the batter). Two batter timeouts or three bowler timeouts in a row forfeit the match. A watchdog forfeits a rival who disappears. |
| Emoji reactions | Each player overwrites `rooms/{id}/reactions/{uid}` = `{e, t}`. Rules allow only room members, emoji 0–7, the real server time, and one reaction per 0.8 s. |
| Delete My Data | One atomic multi-path write nulls `users/{uid}`, `status/{uid}` and `matchmaking_queue/{uid}`. If the server refuses or the device is offline, nothing is deleted and the user is told so. On success, settings reset and the app returns to onboarding. |

Limitation: with no server, each player writes their own `users/{uid}` stats, so a modified client
could inflate *its own* stats. It cannot affect another player's data or the outcome of a live
match's deliveries.

---

## Testing

```sh
# Unit tests + offline end-to-end UI test (onboarding → How to play → Solo vs Legend → Pass & Play →
# Friends → Matches → Profile + edit sheet)
xcodebuild test -project HandCricket.xcodeproj -scheme HandCricket \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=
```

UI tests launch with `-portalOff YES` so the company page never gets in their way, whatever the
console says. `PortalUITests` uses `-portalURL https://example.com` to switch it on instead. Both
arguments only exist in Debug builds, and you can use `-portalURL` yourself to preview a page.

The ad-hoc signing flags matter. A completely unsigned simulator build has no keychain access, and
Firebase Auth then fails to sign in. UI-test screenshots are written to `/tmp/handcricket-uitest`.

### Backend tests (local emulator only, never production)

```sh
# 1. Start the Realtime Database emulator (needs Java 21)
JAVA_HOME=/opt/homebrew/opt/openjdk@21 firebase emulators:start --only database --project finger-cricket-d3e96

# 2. Security-rules suite: 53 allow/deny checks. Loads database.rules.json into its own namespace.
python3 tools/test_rules.py
```

### Online end-to-end tests against a scripted bot

`tools/online_bot.py` plays as a second client against the emulator through the same security
rules. The Debug app connects to the emulator when launched with `-rtdbEmulatorHost 127.0.0.1`.

```sh
# Quick match: bot waits in the queue, the app pairs with it and hosts
python3 tools/online_bot.py quick &
TEST_RUNNER_RUN_ONLINE_TESTS=1 xcodebuild test ... -only-testing:HandCricketUITests/OnlineFlowUITests/testQuickMatchAgainstBot

# Friends room: bot hosts 654321, the app joins
python3 tools/online_bot.py host 654321 &
TEST_RUNNER_RUN_ONLINE_TESTS=1 xcodebuild test ... -only-testing:HandCricketUITests/OnlineFlowUITests/testJoinFriendsRoomHostedByBot

# Quiet queue: NO bot running, so a stand-in takes the match; also sends an emoji
TEST_RUNNER_RUN_ONLINE_TESTS=1 xcodebuild test ... -only-testing:HandCricketUITests/OnlineFlowUITests/testQuickMatchFallsBackToStandIn
```

The bot also throws two emoji per match, so the reactions path runs through the rules too.

Without `TEST_RUNNER_RUN_ONLINE_TESTS=1`, the online UI tests are skipped.

`LiveServerUITests` checks the **live** project instead of the emulator: it creates a room (then
cancels it) and runs Delete My Data end to end. Run it after deploying rules:

```sh
TEST_RUNNER_RUN_LIVE_TESTS=1 xcodebuild test ... -only-testing:HandCricketUITests/LiveServerUITests
```

### Other tools

- `tools/make_icon.swift` renders the 1024 px app icon: `swift tools/make_icon.swift <output.png>`.
