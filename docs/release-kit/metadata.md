# Roovix: App Store metadata

Paste into App Store Connect → App Information and version 1.0, or push it with the asc tool from `asc/`. The character count is in brackets.

| Field | Value |
|---|---|
| Name (30) | Roovix [6] (not yet checked for availability in App Store Connect) |
| Subtitle (30) | Hand cricket, online & solo [27] (en-GB only; other locales empty) |
| Category | Sports (primary). Apple's guidance is that games use Games, so App Review may ask to switch back |
| Price | Free (no ads, no in-app purchases) |
| Age rating | 4+ expected. Answer the questionnaire: no objectionable content; online matches show other players' chosen display names and fixed emoji reactions |
| Privacy Policy URL | https://roovix-app.xyz/privacy-policy/ |
| Support URL | https://roovix-app.xyz/contact/ |
| Marketing URL | https://roovix-app.xyz/ |
| Copyright | 2026 Roovix |

**Keywords (100)** [97] (en-US, en-GB, en-AU, en-CA and hi; the other 34 locales have their own set in `asc/keywords.json`)

```
hand,finger,cricket,odd,even,toss,super over,two player,pass and play,multiplayer,offline,friends
```

**Promotional text (170)** [149]

```
Hand cricket, the playground game, on your iPhone. Face a live player in a Super Over, challenge friends with a room code, or take on Legend offline.
```

**Description** [1641 of 4000] (en-US only; other locales fall back to it)

```
Roovix is hand cricket, the playground finger game, on your iPhone.

Both players throw a number from 1 to 6 at the same time. When you bat, you score your number, unless the bowler throws the same one: then you're out. Call odd or even for the toss, choose to bat or bowl, and beat the shot clock on every ball.

WAYS TO PLAY
• Quick Match: face a live player in a Super Over, one over and one wicket. If nobody else is searching, the computer steps in as a stand-in, so you're never left waiting.
• Friends: host a private room and share its 6-digit code or invite link. Pick the match length.
• Solo: play offline against Rookie, Pro or Legend. Legend learns your habits and counters them.
• Pass & Play: two players on one iPhone, with a cover screen between turns so nobody peeks.

MATCH LENGTHS
Super Over (1 over, 1 wicket), Classic (2 overs, 2 wickets) or Long Game (5 overs, 3 wickets).

POWERS
Each player gets one power per innings. The 2x Power Shot doubles your runs on a ball, so a 6 becomes 12. The Yorker Trap covers your number and the next one when you bowl.

MORE
• Matches: every game you've played, ball by ball, with a full scorecard for each over
• Your form and win streak on the Play tab
• Career stats: matches, wins, win rate, best score, total runs and wickets
• Throw emoji at your rival in online matches
• Choose your name and avatar
• Haptics, sound and the Solo shot clock can be switched off
• How to play is one tap away

No sign-up: you play as a guest from the first launch. Delete my data removes your profile, stats and match history from the phone and from our servers. No ads and no in-app purchases.
```

**What's New** [280] (`asc/release_notes.json`, en-US; other locales fall back to it. App Store Connect doesn't take What's New on a first release, so it shows from the next update.)

```
Welcome to Roovix, hand cricket on your iPhone.

• Quick Match: a fast one-over Super Over, online.
• Friends: open a private room and share the 6-digit code or invite link.
• Solo: take on Rookie, Pro or Legend, who learns your patterns.
• Pass & Play: two players on one iPhone.
```

## Screenshots

6 per locale for all 39 locales, 1206×2622 (6.3" iPhone slot), in `asc/screenshots/<locale>/`: Play tab, a Solo match, Solo setup, Pass & Play, Matches, Profile. Captions are translated per locale; the app's interface is English.

## App Privacy (suggested answers; the publisher confirms)

- **Data collected:** Identifiers → User ID (anonymous Firebase ID); User Content → Gameplay Content (display name, avatar, stats, match moves). Both linked to the anonymous ID, used for App Functionality only.
- **Tracking:** none. No ads, no analytics SDK, no App Tracking Transparency prompt.
- **Deletion:** Profile → Delete my data removes the profile, stats and history on the device and the server.

## App Review notes

Same text as `asc/app_review_information_notes.txt`:

```
1. HOW TO SEE THE APP'S CORE FEATURE IN 2 MINUTES

No account, sign-in or demo credentials are needed. The app signs in
anonymously by itself.

1. Launch. If a web page appears after the splash (our company's
   privacy page, switched on remotely), tap "Continue".
2. On the introduction, tap "Skip" (or "Next", "Next", "Let's play").
3. On the Play tab, scroll to "More ways to play" and tap "Solo".
   Choose "Legend", keep "Super Over", then tap "Start match".
4. The toss: tap "Odd" or "Even", then pick a number from 1 to 6. If
   you win the toss, tap "Bat first" or "Bowl first".
5. Each ball: tap a number from 1 to 6 before the shot clock runs out.
   The batter scores their number unless both pick the same number,
   which is out. A Super Over is 6 balls and 1 wicket per side.
6. When the match ends, tap "Back to home".
7. "Matches" tab: tap any match for its ball-by-ball scorecard.
   "Profile" tab: career stats, settings and "Delete my data".
8. Online: "Find a match" on the Quick Match card pairs you with another
   player who is searching. If nobody is searching after about 10
   seconds, a computer-controlled stand-in takes the match, so the
   player is never left waiting. "Friends" > "Host a room" shows a
   6-digit code that a second device enters with "Join a room".
9. "Pass & Play" is two players on one device. A cover screen hides
   each player's number until both have picked.

2. FUNCTION AND TARGET AUDIENCE

A casual game for anyone who knows hand cricket (also called finger
cricket or odd-even) from the school playground, and for cricket fans
who want a quick match against a friend, a stranger or the computer.

3. EXTERNAL SERVICES

- Firebase Authentication (Google): anonymous sign-in only. No email,
  phone number or other personal details are collected.
- Firebase Realtime Database (Google): matchmaking, private rooms and
  the moves of online matches; the player's chosen display name,
  avatar and game stats, stored under the anonymous ID.
- Firebase Remote Config (Google): whether to show our company page
  after launch, and its address.
No ads, no analytics SDK, no tracking, no location access and no AI
service. "Delete my data" (Profile tab) deletes the player's profile,
stats and history on the device and on the server.

4. REGIONAL DIFFERENCES

None. Every mode works the same in every country.

5. IN-APP PURCHASE

None. The app is free, with no ads.
```
