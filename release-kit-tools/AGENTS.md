# Release kit: agent instructions

Build `<App>-Release-Kit/` for an iOS app (SwiftUI + XcodeGen). The kit has three hand-off parts, generated from the app's own source:

- `Debug/` is the dev build, for video, screenshots and testing. It runs on the simulator and is never uploaded.
- `Production/` is the product build. The publisher archives and uploads it.
- `asc/` is the App Store listing, ready for the `asctool` CLI.

Change the app, its docs or `release-kit.json`, then rebuild with `release_kit.py`. The kit itself is output; edits made inside it are lost on the next build.

`README.md` beside this file is the same guide written for humans. It has full YAML and command examples, so read a step there when you need more detail than this file gives.

## Hard rules

These hold in every step.

1. **Build Debug only.** Use the dev bundle ID on the simulator. Check Production with `xcodebuild -list` and `-showBuildSettings` only, and report it as unbuilt. The publisher archives it.
2. **Keep the two sides sealed.** Debug holds none of Production's bundle IDs, App Group, team or plist, and Production holds none of Debug's. `release_kit.py` enforces this with a leak scan.
3. **Keep IDs private.** Bundle IDs, team IDs, Firebase project and app IDs, and the Apple account email live only in:
   - the app folder: `project.yml`, `Config/`, `release-kit.json`, `asc/config.json`;
   - the private registry.

   Everything else gets no IDs: `metadata.md`, store copy, screenshots, chat, issue trackers.
4. **Use the bundle ID the client gave, exactly.** Until they give one, use the placeholder `com.pending.<app>` and report it as a blocker.
5. **Sign manually.** Set `CODE_SIGN_STYLE: Manual` everywhere. Simulator builds use `CODE_SIGN_IDENTITY[sdk=iphonesimulator*]: "-"`.
6. **Get explicit approval before uploading.** Ask before any upload or submission to App Store Connect.
7. **Keep each code file under 500–600 lines.**

## Inputs you need from the user

- App name. Store it exactly as given, untranslated.
- The registered product bundle ID.
- The client's Apple account email.
- The primary language, which is usually en-US.

Ask for whichever of these is missing. Never guess them.

## Tools

You need `xcodegen`, `oxipng`, `python3`, Xcode 26 or later, and `asctool`. Install asctool with:

```sh
curl -fsSL https://pub-ddf79d0efd9348e0b3804976882f45eb.r2.dev/asctool/install.sh | bash
```

| File here | Purpose |
|---|---|
| `release_kit.py` | Builds the kit from `<App>/release-kit.json` |
| `make-store-screenshots.swift` | Adds a caption frame to raw captures for 39 locales at 1206×2622 |
| `templates/release-kit.json` | Starting config |
| `templates/asc/` | Starting `asc/` folder |
| `templates/docs/` | `captions.json`, plus example `metadata.md` and `video-steps.md` |
| `templates/StoreShotsUITests.swift.example` | UI test that captures the raw store shots |

## Steps

### 1. Project shape

In `project.yml`, Debug and Release must differ only in `APP_BUNDLE_ID` and `APP_GROUP`:

- The app target uses `PRODUCT_BUNDLE_IDENTIFIER: $(APP_BUNDLE_ID)`.
- Extensions use `$(APP_BUNDLE_ID).<suffix>`.
- Entitlements use `$(APP_GROUP)`.
- A post-build script copies `Config/$CONFIGURATION/GoogleService-Info.plist` into the app bundle.

**Done when** `xcodegen generate` succeeds and a Debug simulator build's `Info.plist` shows the dev bundle ID.

### 2. Firebase

The app has its own Firebase project with two iOS apps:

- The dev app (dev bundle ID). Its plist goes in `Config/Debug/`.
- The product app (registered bundle ID). Its plist goes in `Config/Release/`. Create this one only after the client gives the bundle ID.

Keep both plists gitignored.

**Done when** each plist's `BUNDLE_ID` equals the bundle ID of its configuration:

```sh
/usr/libexec/PlistBuddy -c 'Print :BUNDLE_ID' Config/<Config>/GoogleService-Info.plist
```

### 3. Debug presets

The app supports these launch arguments:

| Argument | Effect |
|---|---|
| `-demoData` | Loads realistic sample data |
| `-skipOnboarding` | Opens straight on Home |
| `-resetData` | Fresh install, kept in memory |
| `--ui-testing` | No ads, no Firebase |

Each argument set becomes a scheme in `release-kit.json` under `debug.schemes`. Apps that show money also get a `DefaultCurrency` Info.plist hook, set to `USD` through `debug.info`.

**Done when** the video person can pick a scheme, press Run, and record without changing any settings.

### 4. Listing

Write `docs/release-kit/metadata.md` first, then the same content as `asc/` (start from the templates). Every claim must describe something the app really does. Button labels are grepped from the source, not remembered.

| Field | Limit | Rule |
|---|---|---|
| Name | 30 | As the client gave it. Goes in `name.json` en-US only, with `specific_name_locales: {}`. |
| Subtitle | 30 | en-GB only: `{"en-US": "", "en-GB": "…"}` |
| Description | 4000 | en-US only. Other locales fall back to it. |
| Keywords | 100 | One set per locale, for all 39 locales. Comma-separated with no spaces, no repeats, no app name, no competitor names. `hi` and `en-*` use the English set. |
| Promotional text | 170 | Goes in `metadata.md` only. |
| Review notes | none | Goes in `asc/app_review_information_notes.txt` as numbered sections: core feature in N minutes with exact taps, audience, external services, regional differences, in-app purchases. |

Fill in `asc/config.json`:

- `metadata.package_id`: the product bundle ID.
- `email`: the client's Apple account email.
- Name, support/privacy/marketing URLs, category and copyright.
- `localizations`: the 39 codes. `default_language`: `en-US`.
- Leave `key_id`, `issuer_id` and `app_id` as `YOUR_…`.

The 39 locales:

```text
ar-SA ca cs da de-DE el en-AU en-CA en-GB en-US es-ES es-MX fi fr-CA fr-FR he hi hr hu id it ja ko ms nl-NL no pl pt-BR pt-PT ro ru sk sv th tr uk vi zh-Hans zh-Hant
```

`hi` is written in English with en-GB spelling. It never uses Devanagari.

**Done when** all of these hold:

- Every limited field shows a character count within its limit.
- `bash ~/.asctool/scripts/validate.sh`, run from the app folder, shows no `[FAIL]`. Warnings that fallback fields are `empty` are expected.
- Every URL returns 200.

### 5. Store screenshots

1. **Capture.** Copy the UI test template into `UITests/` and change its taps to match the app's screens. Name each capture without a number (`home`, `list`), because the framer adds the number. Run it on an **iPhone 17** simulator, which captures at 1206×2622 natively:
   ```sh
   TEST_RUNNER_SCREENSHOT_DIR="$PWD/docs/app-store/raw" xcodebuild test \
     -project <App>.xcodeproj -scheme <App> -configuration Debug \
     -destination 'platform=iOS Simulator,name=iPhone 17' \
     -only-testing:<App>UITests/StoreShotsUITests
   ```
   Open every capture before going on. Reject any that show a keyboard, a half-finished animation or a leftover search bar.
2. **Captions.** In `docs/app-store/captions.json`, `shots` lists the raw file names in upload order. `locales` maps each of the 39 codes to one caption per shot. Each caption contains exactly one `\n`, giving two short, balanced lines written natively in that language.
3. **Render.** Copy `make-store-screenshots.swift` to `scripts/` and change only `top`, `bottom` and `gold` to the app's palette. Then run:
   ```sh
   swift scripts/make-store-screenshots.swift docs/app-store/raw docs/app-store/captions.json asc/screenshots 1206x2622
   ```

**Done when** all of these hold:

- Every locale has every shot in `asc/screenshots/<locale>/`, as 1206×2622 opaque RGB PNGs.
- A contact sheet of ar-SA, he, th, ja, zh-Hant and the longest Latin locale reads correctly.
- This reports 0 errors:
  ```sh
  asc screenshots validate --path asc/screenshots/en-US --device-type IPHONE_61
  ```

### 6. Video steps

Write `docs/release-kit/video-steps.md` (start from the example). It covers:

- **Setup:** open `Debug/<App>.xcodeproj`, pick the demo scheme and an iPhone 17 Pro Max simulator, press Run, then go through the privacy page, **Continue**, and the tracking prompt (**Allow**).
- **Shot list:** at most 60 seconds. Each shot gives its time, its scheme, the exact taps with button labels in bold, and a caption.
- **Export:** an H.264 `.mp4` of up to 60 s, and a 15–30 s app preview at 886×1920.

**Done when** every label in the file matches one in the app source, and the shot times add up to 60 s or less.

### 7. Build the kit

Copy `templates/release-kit.json` into the app folder and fill it in:

| Key | Value |
|---|---|
| `debug.config` / `production.config` | Configuration names from `project.yml` |
| `debug.team` | The dev team ID |
| `production.team` | `""`, because the publisher sets their own |
| `debug.ownWords` | Words that must never appear in Production |
| `debug.schemes` | Scheme name → launch arguments |
| `production.dropTargets` | The test targets |
| `steps` | Per-side README text. Production's text names the App IDs to register, manual signing, archiving and the asc upload. |

From the folder that contains the app, run:

```sh
python3 release-kit-tools/release_kit.py <App>
```

The script deletes and rebuilds the kit, runs `xcodegen generate` in each side, copies and oxipng-compresses the screenshots, and leak-scans both sides. If the scan names a file, remove the ID from that file in the app (usually `metadata.md`), then rebuild.

Add these to the app's `.gitignore`:

```text
/<App>-Release-Kit/
/asc/screenshots/
/asc/config.json
/asc/AuthKey_*.p8
```

**Done when** the script prints `OK` and `forbidden-word scan clean` for both sides.

### 8. Verify

**Debug: run it for real.**

1. Run the unit tests:
   ```sh
   cd <App>/<kitDir>/Debug
   xcodebuild test -project <App>.xcodeproj -scheme <App> \
     -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:<App>Tests
   ```
2. Install the app and launch it with the demo scheme's arguments.

Debug is verified when all of these hold:

- The tests pass.
- The privacy page loads at launch.
- **Continue** leads to the tracking prompt.
- Home shows the demo data.
- The built `Info.plist` has the dev bundle ID and the right display name.

**Production: inspect only.**

```sh
cd <App>/<kitDir>/Production
xcodebuild -list -project <App>.xcodeproj
xcodebuild -showBuildSettings -project <App>.xcodeproj -target <App> -configuration Release \
  | grep -E " (PRODUCT_BUNDLE_IDENTIFIER|APP_GROUP|CODE_SIGN_STYLE) = "
/usr/libexec/PlistBuddy -c 'Print :BUNDLE_ID' Config/GoogleService-Info.plist
```

Production is verified when:

- The project lists only the Release configuration and no test targets.
- The bundle ID and App Group are the product ones.
- Signing is Manual.
- The plist's `BUNDLE_ID` equals the product bundle ID.

### 9. Report

Report the kit path and what you verified. Then list every blocker, for example:

- a placeholder bundle ID;
- placeholder ad IDs;
- an unchecked name;
- an unconfirmed App Group;
- captions or keywords that no native speaker has reviewed.

Hand-off:

- **Video and screenshot person:** `Debug/`, `Video-Steps.md`, `Metadata.md`.
- **Publisher:** `Production/`, `asc/`, `Metadata.md`. They register the App IDs, set their team and profiles, archive, fill in the `asc/config.json` keys, add `AuthKey_<id>.p8`, and run `asctool all` from the kit folder.

## Gotchas

- `xcodegen generate --quiet` crashes on XcodeGen 2.46, so run it without the flag.
- `xcodebuild test` passes environment variables to the test runner only when they start with `TEST_RUNNER_`.
- Typing `"\n"` into a field during a UI test can submit the form. Change focus or tap elsewhere instead.
- A `.searchable` list that pops back to a form must close its search (`isPresented:`) first. Otherwise the search bar stays over the form.
- Captures named `01-home` come out as `01-01-home`, so name raw captures without a number.
- The asc tool routes screenshots by width:
  - 1206 or 1179 wide: the 6.3" slot.
  - 1284 or 1242: the 6.5" slot.
  - 1320, 1290 or 1260: the 6.9" slot.

  Use asctool v3.5.0 or later. It also fixes the `((n++))` exit under `set -e`.
