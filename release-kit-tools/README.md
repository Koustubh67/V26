# Release kit guide: asc, Debug and Production

How to turn an iOS app (SwiftUI, XcodeGen) into the three things we hand over for every client app:

| Output | Who uses it | What it is |
|---|---|---|
| `Debug/` | Video and screenshot people, testers | The dev build: dev bundle ID, dev Firebase plist, demo schemes. Simulator only, never uploaded. |
| `Production/` | The publisher | The product build: the registered bundle ID and the product Firebase plist, nothing else. Archived and uploaded from their Mac. |
| `asc/` | The publisher | The App Store listing as a folder for the `asctool` CLI: name, subtitle, description, keywords, review notes, screenshots for 39 locales. |

All three live in one folder, `<App>-Release-Kit/`, built by `release_kit.py` from the app's own source. You never edit the kit by hand: change the app, the docs or `release-kit.json`, then rebuild.

```text
<App>/                          the app repo (you edit this)
  project.yml                   XcodeGen spec with Debug + Release configurations
  Config/Debug/GoogleService-Info.plist
  Config/Release/GoogleService-Info.plist
  release-kit.json              what goes into each side of the kit
  docs/release-kit/metadata.md  listing, human-readable
  docs/release-kit/video-steps.md
  docs/app-store/captions.json  screenshot captions per locale
  docs/app-store/raw/           raw UI captures (from a UI test)
  scripts/make-store-screenshots.swift
  asc/                          listing JSON + asc/screenshots/<locale>/
  <App>-Release-Kit/            generated, gitignored
    Debug/  Production/  asc/  Metadata.md  Video-Steps.md
```

Worked examples on the MacBook: `ClientApps/Novaglobe/` (NeVa Space) and `ClientApps/Novodime/` (Novadime).

## Ground rules

- **Never build Production locally.** No archive, no `xcodebuild` with the Release configuration, on any of our Macs. Build and test Debug only. Production is checked with `xcodebuild -list` and `-showBuildSettings`, and the publisher archives it.
- **Sides are sealed.** Debug holds no product bundle ID, App Group, team or plist, and Production holds none of Debug's. `release_kit.py` fails the run if it finds a leak.
- **Keep IDs private.** Bundle IDs, team IDs, Firebase project and app IDs, and the Apple account email stay in the app folder and the private registry. Never put them in ClickUp, chat, store copy, screenshots or `Metadata.md`. The kit's `Production/` and `asc/config.json` go to the publisher only.
- **Never invent a product bundle ID.** Use a clearly marked placeholder (`com.pending.<app>`) until the client gives the registered one.
- **Manual signing everywhere** (`CODE_SIGN_STYLE: Manual`). Simulator builds need no signing.
- **Where it runs:** the Mac Studio does development (Debug builds, tests, captures when asked). The kit and the `asc/` folder are built on the MacBook after `studio pull-src <App>`.
- Keep code files under 500–600 lines.

## Tools (one-time setup)

```sh
brew install xcodegen oxipng
curl -fsSL https://pub-ddf79d0efd9348e0b3804976882f45eb.r2.dev/asctool/install.sh | bash   # asctool
```

Also Xcode 26 or later and `python3`. This folder holds:

| File | Use |
|---|---|
| `release_kit.py` | Builds `<App>-Release-Kit/` from `release-kit.json` |
| `make-store-screenshots.swift` | Frames raw captures with a translated caption, 39 locales, 1206×2622 |
| `templates/release-kit.json` | Starting `release-kit.json` |
| `templates/asc/*` | Starting `asc/` folder (config, name, subtitle, description, keywords, notes) |
| `templates/docs/*` | `captions.json`, and example `metadata.md` / `video-steps.md` |
| `templates/StoreShotsUITests.swift.example` | UI test that captures the store screenshots |

## Step 1: Project shape

The app must be an XcodeGen project with two configurations that differ only in IDs:

```yaml
settings:
  base:
    CODE_SIGN_STYLE: Manual
    DEVELOPMENT_TEAM: <DEV_TEAM_ID>
    "CODE_SIGN_IDENTITY[sdk=iphonesimulator*]": "-"
  configs:
    Debug:
      APP_BUNDLE_ID: <dev bundle ID>
      APP_GROUP: group.<dev bundle ID>
    Release:
      APP_BUNDLE_ID: <product bundle ID or com.pending.<app>>
      APP_GROUP: group.<product bundle ID>
targets:
  <App>:
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: $(APP_BUNDLE_ID)
    postBuildScripts:
      - name: Copy Firebase config for this configuration
        script: |
          src="$SRCROOT/Config/$CONFIGURATION/GoogleService-Info.plist"
          [ -f "$src" ] || { echo "error: $src is missing"; exit 1; }
          cp "$src" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/GoogleService-Info.plist"
  <App>Widget:
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: $(APP_BUNDLE_ID).widget
```

Entitlements use `$(APP_GROUP)`. Done when `xcodegen generate` works and a Debug simulator build shows the dev bundle ID in the built `Info.plist`.

## Step 2: Firebase, two iOS apps in the app's own project

Each app has its own Firebase project, holding two iOS apps:

1. **Dev app** with the dev bundle ID → download its plist to `Config/Debug/GoogleService-Info.plist`.
2. **Product app** with the registered bundle ID, created only once the client gives it → `Config/Release/GoogleService-Info.plist`.

The plist's `BUNDLE_ID` must equal the built bundle ID, or Firebase doesn't start. Check with `/usr/libexec/PlistBuddy -c 'Print :BUNDLE_ID' Config/Release/GoogleService-Info.plist`. Both plists are gitignored (`Config/*/GoogleService-Info.plist`).

## Step 3: Demo data for Debug

The video person must be able to press Run and record, without setting anything up. The app needs launch arguments, used for testing only:

- `-demoData`: fills realistic sample data on first launch.
- `-skipOnboarding`: opens straight on Home.
- `-resetData`: fresh, in-memory install (for onboarding shots).
- `--ui-testing`: UI tests only (no ads, no Firebase).

Each becomes a scheme in the Debug side (`schemes` in `release-kit.json`). If the app shows money, add a `DefaultCurrency` Info.plist hook and preset `USD` through `debug.info`.

## Step 4: Listing (`docs/release-kit/metadata.md` + `asc/`)

Write `metadata.md` first (see `templates/docs/metadata.md.example`), then the same content as `asc/` (copy `templates/asc/`). Every claim must be something the app really does; use the real button labels (grep the source).

| Field | Limit | Rule |
|---|---|---|
| Name | 30 | Exactly the name the client gave. Never translated (`name.json` en-US only, `specific_name_locales: {}`) |
| Subtitle | 30 | **en-GB only**: `{"en-US": "", "en-GB": "…"}`, so every other locale is empty |
| Description | 4000 | **en-US only**: other locales fall back to it |
| Keywords | 100 | Per locale, all 39 locales: comma-separated, no spaces after commas, no app name, no competitor names. `hi` and `en-*` use the English set |
| Promotional text | 170 | In `metadata.md` only |
| Review notes | – | `asc/app_review_information_notes.txt`: numbered sections (core feature in N minutes with exact taps, audience, external services, regional differences, in-app purchases) |

`asc/config.json`:

- `metadata.package_id` = product bundle ID, `email` = the client's Apple account email, plus name, URLs, category and copyright.
- `localizations` = the 39 codes; `default_language` = `en-US`.
- `key_id`, `issuer_id`, `app_id` stay `YOUR_…` until the publisher fills them in; the `AuthKey_<id>.p8` goes next to `config.json`.

Any locale missing or empty in a JSON file falls back to en-US; that is how one entry covers every locale.

The 39 locales: `ar-SA ca cs da de-DE el en-AU en-CA en-GB en-US es-ES es-MX fi fr-CA fr-FR he hi hr hu id it ja ko ms nl-NL no pl pt-BR pt-PT ro ru sk sv th tr uk vi zh-Hans zh-Hant`. For `hi`, use English with en-GB spelling, never Devanagari.

Check (from the app folder): `bash ~/.asctool/scripts/validate.sh` (installed by asctool). Done when it shows no `[FAIL]`. Also check every URL returns 200: `curl -s -o /dev/null -w '%{http_code}' <url>`.

## Step 5: Store screenshots

1. **Capture raw UI.** Copy `templates/StoreShotsUITests.swift.example` into `UITests/`, change the taps to your app's screens, and run it on an **iPhone 17** simulator (native 1206×2622) with demo data:
   ```sh
   TEST_RUNNER_SCREENSHOT_DIR="$PWD/docs/app-store/raw" xcodebuild test \
     -project <App>.xcodeproj -scheme <App> -configuration Debug \
     -destination 'platform=iOS Simulator,name=iPhone 17' \
     -only-testing:<App>UITests/StoreShotsUITests
   ```
   Name captures without a number (`home.png`, `replay.png`); the framer adds `01-`, `02-`. Look at every capture before going on: no keyboard, no half-finished animations, no leftover search bars.
2. **Captions.** `docs/app-store/captions.json`: `shots` (the raw file names, in upload order) and `locales`, with 6 captions per locale. Each caption has exactly one `\n`, giving two short, balanced lines written per language.
3. **Render.** Copy `make-store-screenshots.swift` to `scripts/`, change only its colours (`top`, `bottom`, `gold`) to the app's palette, then:
   ```sh
   swift scripts/make-store-screenshots.swift docs/app-store/raw docs/app-store/captions.json asc/screenshots 1206x2622
   ```
   Output: `asc/screenshots/<locale>/01-home.png` …, as 1206×2622 opaque RGB (App Store Connect rejects alpha). 1179×2556 is the other allowed size.
4. **Check.** Look at a contact sheet of ar-SA, he, th, ja, zh-Hant and the longest Latin locale. Then run `asc screenshots validate --path asc/screenshots/en-US --device-type IPHONE_61`; it should report 0 errors.

## Step 6: Video steps

`docs/release-kit/video-steps.md` (see the example): setup (open `Debug/<App>.xcodeproj`, pick the demo scheme and an iPhone 17 Pro Max simulator, Run, then privacy page → **Continue** → tracking → **Allow**), and a 60-second shot list. The table gives each shot's time, scheme, exact taps with button labels in bold, and a caption. Add widgets during setup, not on camera. Export: promo up to 60 s as H.264 `.mp4`; the App Store app preview is a 15–30 s cut at 886×1920.

## Step 7: `release-kit.json` and build the kit

Copy `templates/release-kit.json` into the app folder and fill it in:

- `debug.config` / `production.config`: configuration names from `project.yml`.
- `debug.team`: the dev team ID. `production.team`: `""`, because the publisher sets their own.
- `debug.ownWords`: names that must never appear in Production (e.g. our company name).
- `debug.schemes`: scheme name → launch arguments.
- `production.dropTargets`: test targets.
- `steps`: the README text each side gets. Production lists the App IDs to register, manual signing, archive and the asc upload.

Then, from the folder that holds the app:

```sh
python3 release-kit-tools/release_kit.py <App>
```

It wipes and rebuilds `<App>/<kitDir>/`, runs `xcodegen generate` in each side, copies and oxipng-optimises the screenshots, and leak-scans both sides. Done when it prints `OK` and `forbidden-word scan clean` for both sides. If the scan names a file, remove the ID from that source file (usually `metadata.md`), never from the kit.

Add to the app's `.gitignore`:

```text
/<App>-Release-Kit/
/asc/screenshots/
/asc/config.json
/asc/AuthKey_*.p8
```

## Step 8: Verify

**Debug (really run it):**

```sh
cd <App>/<kitDir>/Debug
xcodebuild test -project <App>.xcodeproj -scheme <App> \
  -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:<App>Tests
```

Then install it and launch it with the demo scheme's arguments. Confirm the privacy page loads at launch, **Continue** leads on to the tracking prompt, and Home shows the demo data. Check the built `Info.plist` has the dev bundle ID and the right display name.

**Production (inspect only, never build):**

```sh
cd <App>/<kitDir>/Production
xcodebuild -list -project <App>.xcodeproj          # Release only, no test targets
xcodebuild -showBuildSettings -project <App>.xcodeproj -target <App> -configuration Release \
  | grep -E " (PRODUCT_BUNDLE_IDENTIFIER|APP_GROUP|CODE_SIGN_STYLE) = "
/usr/libexec/PlistBuddy -c 'Print :BUNDLE_ID' Config/GoogleService-Info.plist   # = product bundle ID
```

## Step 9: Hand over

- **To the video/screenshot person:** `Debug/`, `Video-Steps.md`, `Metadata.md`.
- **To the publisher:** `Production/`, `asc/`, `Metadata.md`. They:
  1. register the App IDs (app + `.widget`) with the App Group, and make App Store distribution profiles;
  2. set their team and the profiles in Xcode (manual signing);
  3. archive with **Any iOS Device (arm64)** → Distribute App → App Store Connect;
  4. fill `asc/config.json` (`key_id`, `issuer_id`, `app_id`), put `AuthKey_<id>.p8` next to it, and run `asctool all` from the kit folder (the one that holds `asc/`).

Report anything that would block them: a placeholder bundle ID, placeholder ad IDs, an unchecked name, a launch screen that can't be passed.

## Checklist

- [ ] `project.yml`: Debug and Release IDs set, Manual signing, plist copy script
- [ ] Both Firebase plists present, each `BUNDLE_ID` matching its configuration
- [ ] `-demoData` / `-skipOnboarding` / `-resetData` work
- [ ] `metadata.md` written, every limited field counted
- [ ] `asc/`: name untranslated, subtitle en-GB only, description en-US only, 39 keyword sets; `validate.sh` shows no `[FAIL]`
- [ ] Raw captures checked; 39 × 6 screenshots rendered at 1206×2622 RGB; contact sheet read
- [ ] `video-steps.md` uses the real labels and stays within 60 s
- [ ] `release_kit.py` prints `OK`, both leak scans clean
- [ ] Debug tested and launched; Production inspected, not built
- [ ] Kit, `asc/screenshots/`, `asc/config.json`, `*.p8` are gitignored

## Gotchas

- `xcodegen generate --quiet` crashes on XcodeGen 2.46; the script runs it without the flag.
- `xcodebuild test` passes environment variables to the test runner only with the `TEST_RUNNER_` prefix.
- In a capture UI test, typing `"\n"` into a field can submit the form. Close the keyboard by moving focus or tapping elsewhere instead.
- A `.searchable` list that pops back to a form must close its search (`isPresented:`) first, or the search bar stays over the form.
- The asc tool routes screenshots by size: 1206/1179 wide → 6.3" slot, 1284/1242 → 6.5", 1320/1290/1260 → 6.9". Use asctool v3.5.0 or later.
- Older asc tool scripts used `((n++))` under `set -e`, which exits when n is 0. v3.5.0 has the fix.
