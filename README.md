# Roovix

Native iOS (SwiftUI) take on the playground "finger cricket" game, built from
[`gemini-code-1796891487156.md`](gemini-code-1796891487156.md) (the PRD). Modes:

| Mode | Where it runs |
| --- | --- |
| **Quick Match**: Super Over (1 over, 1 wicket), live matchmaking. If nobody else is searching after 9–14 s, a stand-in player (the computer, with human-like timing) takes the match. | Firebase Realtime Database (stand-in plays on the device) |
| **Friends**: private room, 6-digit code or `roovix://join/123456` link, choice of match length | Firebase Realtime Database |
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

1. Put the Firebase config in place (gitignored). Debug and Release both use the one iOS app in
   `roovix-bebe0`, bundle id `com.tuanhoanganh.roovix`, so `Config/Debug/GoogleService-Info.plist`
   and `Config/Release/GoogleService-Info.plist` are the same file. Download it again with:

   ```sh
   firebase apps:sdkconfig IOS 1:281670053753:ios:bef8e01f6980b4eb9d89a8 --project roovix-bebe0
   ```

   A build step copies the one for the current configuration into the app. Signing is manual;
   simulator builds need no team. For a device, set the team and profile under *Signing & Capabilities*.
2. Run on a simulator or device. Offline modes work immediately.
3. Online modes need the security rules in `database.rules.json` (deployed to
   `roovix-bebe0` on 2026-12-14). Re-deploy after changing them:

   ```sh
   firebase deploy --only database --project roovix-bebe0
   ```

### Firebase project checklist (`roovix-bebe0`)

- **Authentication → Anonymous**: enabled (verified working).
- **Realtime Database**: `https://roovix-bebe0-default-rtdb.firebaseio.com`. Both plists carry it as
  `DATABASE_URL`; `FirebaseService` also keeps it as a fallback.
- Accounts are anonymous only (no Sign in with Apple). Stats live on the device and are mirrored to
  `users/{uid}`; deleting the app starts a new anonymous player.
- **Remote Config → company page.** Launch order: launch screen (app icon) → splash (app icon,
  stays up until Firebase is ready) → company page (only if switched on) → onboarding or the Play
  tab. The page is full screen with no top bar or status bar, and back / forward / home / reload
  at the bottom. There is no Continue button: the page stays open, and only an unrecoverable error
  on the main page closes it and carries on into the app:

  | Main page response | What happens |
  | --- | --- |
  | HTTP 2xx | Shown |
  | HTTP 3xx | Redirect followed in the page, even to another domain (that domain then stays in the app) |
  | HTTP 4xx (404, 403…) | The server's page is shown; the player recovers with Back, Home or Reload |
  | HTTP 5xx, or no response at all (offline, DNS, TLS, timeout) | Unrecoverable: the page closes and the app opens |

  Errors in a page's images, scripts or embedded frames never close it. A parameter's default
  value applies in every country. Only `Portal` exists in the console so far; the others are
  optional and fall back to the app's built-in values:

  | Key | Type | Value |
  | --- | --- | --- |
  | `Portal` | Boolean | `true` shows the page; the app's default is `false` (skip it) |
  | `portal_url` | String | `https://` address; anything else is ignored. Built-in default: `https://roovix-app.xyz/privacy-gdpr/` |
  | `portal_title` | String | Not shown at the moment (the page has no top bar) |
  | `portal_allowed_host` | String | Domain kept in the app (optional; defaults to the URL's domain). Other links open in Safari |

  The splash also waits up to 5 s from launch for anonymous sign-in (instant for a returning
  player). It waits up to 4 s for the latest values; if it's slower or offline, the values from the
  last launch are used. A fresh install has no earlier values, so its first launch may wait up to
  10 s (its first fetch also registers the install with Firebase). Release builds re-fetch at most every 15 minutes, so a change in the console
  reaches players on their next launch after that.

  To keep launch quick, the page starts loading under the splash as soon as the app opens, using
  the values from the last launch; if the fresh values switch it off or change its address, the
  app follows them. The splash lifts once the page has drawn its content (web fonts and images
  may still be arriving), after at least 1.2 s.

> If you regenerate the project (`xcodegen generate`), the signing team in `project.yml` is empty,
> so set it again in Xcode or add `DEVELOPMENT_TEAM` to `project.yml`.

### Debug launch arguments

Debug builds only (`Roovix/Core/LaunchOptions.swift`); Release ignores them.

| Argument | Effect |
| --- | --- |
| `-demoData` | Demo player **Sam_Sixes** with career stats and 10 matches (real scorecards, made by the rules engine). Reloaded at every launch. |
| `-skipOnboarding` | Opens straight on the Play tab |
| `-resetData` | Starts like a fresh install: local data cleared and a new anonymous player |
| `-portalOff YES` / `-portalURL https://…` | Company page off, or on with a preview address |
| `-rtdbEmulatorHost 127.0.0.1` | Use the local Realtime Database emulator |

### Release kit

`release-kit.json` describes the hand-over kit; `release-kit-tools/README.md` is the full guide.

```sh
# Store screenshots: raw captures on a 1206×2622 simulator, then framed for 39 locales
TEST_RUNNER_SCREENSHOT_DIR="$PWD/docs/app-store/raw" xcodebuild test -project Roovix.xcodeproj \
  -scheme Roovix -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  -only-testing:RoovixUITests/StoreShotsUITests
swift scripts/make-store-screenshots.swift docs/app-store/raw docs/app-store/captions.json asc/screenshots 1206x2622

# Build Roovix-Release-Kit/ (Debug/, Production/, asc/, Metadata.md, Video-Steps.md)
python3 release-kit-tools/release_kit.py .
```

Listing sources: `docs/release-kit/metadata.md`, `docs/release-kit/video-steps.md`, `asc/` (run
`LC_ALL=en_US.UTF-8 bash ~/.asctool/scripts/validate.sh`; without a UTF-8 locale it counts bytes
and wrongly fails non-Latin keywords).

---

## Architecture (MVVM)

```
Roovix/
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
    ├── Screens/      Splash, PortalView (company page), MainTabView (floating tab bar), Play,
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
xcodebuild test -project Roovix.xcodeproj -scheme Roovix \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=
```

UI tests launch with `-portalOff YES` so the company page never gets in their way, whatever the
console says. `PortalUITests` uses `-portalURL https://example.com` to switch it on instead. Both
arguments only exist in Debug builds, and you can use `-portalURL` yourself to preview a page.

The ad-hoc signing flags matter. A completely unsigned simulator build has no keychain access, and
Firebase Auth then fails to sign in. UI-test screenshots are written to `/tmp/roovix-uitest`.

### Backend tests (local emulator only, never production)

```sh
# 1. Start the Realtime Database emulator (needs Java 21)
JAVA_HOME=/opt/homebrew/opt/openjdk@21 firebase emulators:start --only database --project roovix-bebe0

# 2. Security-rules suite: 53 allow/deny checks. Loads database.rules.json into its own namespace.
python3 tools/test_rules.py
```

### Online end-to-end tests against a scripted bot

`tools/online_bot.py` plays as a second client against the emulator through the same security
rules. The Debug app connects to the emulator when launched with `-rtdbEmulatorHost 127.0.0.1`.

```sh
# Quick match: bot waits in the queue, the app pairs with it and hosts
python3 tools/online_bot.py quick &
TEST_RUNNER_RUN_ONLINE_TESTS=1 xcodebuild test ... -only-testing:RoovixUITests/OnlineFlowUITests/testQuickMatchAgainstBot

# Friends room: bot hosts 654321, the app joins
python3 tools/online_bot.py host 654321 &
TEST_RUNNER_RUN_ONLINE_TESTS=1 xcodebuild test ... -only-testing:RoovixUITests/OnlineFlowUITests/testJoinFriendsRoomHostedByBot

# Quiet queue: NO bot running, so a stand-in takes the match; also sends an emoji
TEST_RUNNER_RUN_ONLINE_TESTS=1 xcodebuild test ... -only-testing:RoovixUITests/OnlineFlowUITests/testQuickMatchFallsBackToStandIn
```

The bot also throws two emoji per match, so the reactions path runs through the rules too.

Without `TEST_RUNNER_RUN_ONLINE_TESTS=1`, the online UI tests are skipped.

`LiveServerUITests` checks the **live** project instead of the emulator: it creates a room (then
cancels it) and runs Delete My Data end to end. Run it after deploying rules:

```sh
TEST_RUNNER_RUN_LIVE_TESTS=1 xcodebuild test ... -only-testing:RoovixUITests/LiveServerUITests
```

### Other tools

- `tools/make_icon.swift` renders the 1024 px app icon: `swift tools/make_icon.swift <output.png>`.
