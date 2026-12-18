# Arqam Keyboard (أرقام): working notes for Claude

Owner: **Elyas** (Muscat, Oman). He works from a MacBook Pro 2016 running **Fedora Linux: no Xcode, no Mac**.
Everything is built on GitHub Actions (macOS runners) and tested on his iPhone through **TestFlight**.

## Hard rules
1. **Never push to `main` without asking Elyas first, every time.** A push to `main` starts a TestFlight build.
   End the reply with the question on its own line: *"Want me to push the latest changes to main, which starts a TestFlight build?"*
2. To check that code compiles, push to **`dev`** (force-push is fine): `build-check.yml` builds for the Simulator, no signing, no upload. This needs no permission.
3. No guessing fixes for device problems: find evidence first (crash report, the Keyboard speed list, Apple docs, known community fixes).
4. Keep `eamalhajri/arqam` code private-minded: Elyas will make this repo private after the App Store release. The privacy policy lives in the separate **public** repo `eamalhajri/arqam-privacy` (`index.html`, GitHub Pages) → https://eamalhajri.github.io/arqam-privacy/
5. Explain in plain words; Elyas is technical but not an iOS developer. Short replies, steps numbered.

## What the app is
A SwiftKey-like iPhone/iPad keyboard whose main feature is a **fixed number row with many digit types** (Western, Arabic-Indic, Persian, Devanagari…), plus:
13 languages (English, Arabic, Persian, Urdu, Hindi, French, Spanish, Portuguese, German, Italian, Turkish, Russian, Greek), word suggestions that learn on-device (incl. emoji used after words), emoji panel with search and skin tones (4–7 rows), clipboard (Full Access), themes (free + paid packs + your-own-photo theme maker), key sounds and key fonts (paid packs), quick options panel, number pad for number fields.
App UI is localised in English, Arabic, Spanish, French, German.

## Layout
- `project.yml`: XcodeGen. Targets: `Arqam` (app, `com.elyas.arqam`) and `ArqamKeyboard` (extension, `com.elyas.arqam.keyboard`). iOS 17+. Swift 5 mode. App Group `group.com.elyas.arqam`.
- `App/`: container app (SwiftUI): `ContentView` (hub cards), `ThemesView`, `ThemeMakerView`, `SoundsFontsViews`, `Store` (StoreKit 2), `InfoViews` (Privacy, Full Access + TestFlight-only *Keyboard speed* list).
- `Keyboard/`: extension. `KeyboardViewController` (UIInputViewController, text proxy, clipboard, suggestions, emoji learning), `KeyboardState` (ObservableObject), `KeyboardView` (SwiftUI in a UIHostingController), `KeyboardLayout` (key frames), `TouchEngine` (UIKit touch handling for keys), `SuggestionBar` (top bar = "row 5"), `EmojiPanel`, `EmojiSearch`, `WordPredictor`.
- `Shared/` (both targets): `SettingsStore` (settings JSON in the App Group; `save()` posts the Darwin signal `SettingsSignal` so the keyboard reloads), `KeyboardLanguage` + `languages.json`, `NumeralSystem`, `Theme`, `Premium` + `premium-themes.json`, `KeySounds`, `KeyFonts`, `ClipboardStore`, `OpenTiming` (TestFlight diagnostics), `AppInfo` (privacy URL), `Localizable.xcstrings`.
- Assets: `Keyboard/Resources/` (Art JPEGs, Sounds WAVs, Fonts TTFs), `App/Resources/ThemeThumbs/`, `docs/font-licenses/`.
- `scripts/l10n/`: **translations live here**. Add new UI strings to `translations.py` (EN, AR, ES, FR, DE), then run `python3 scripts/l10n/make_xcstrings.py` to regenerate `Shared/Localizable.xcstrings`. `make_languages.py` rebuilds `Shared/languages.json`.

## Lessons learned (don't repeat)
- **Never put `.allowsHitTesting(false)` on a wrapper around the keys or the keyboard background**: build 22 made every key dead except the top bar.
- **Never make the keyboard's touch areas fully transparent** (`.clear`): iOS ignores touches on transparent pixels in a keyboard extension, so with the Automatic theme all letter keys were dead (builds ≤29). Use alpha 0.001 (`TouchView.backgroundColor`, root background `Color.black.opacity(0.001)`).
- The app has its own `ToolbarItem` enum → write `SwiftUI.ToolbarItem`; StoreKit's `Transaction` → `StoreKit.Transaction`.
- Long SwiftUI expressions fail with "unable to type-check": split into helper properties.
- Keyboard memory limit is ~60 MB; decode images off the main thread and only the one in use.
- Nothing slow before the keyboard shows: clipboard / Full Access / text-proxy reads run after `viewDidAppear` (or off the main thread).
- Text direction of the app's text box: set `primaryLanguage` (done in `applyPrimaryLanguage()`); don't mirror the keyboard's own top bar.
- GitHub macOS runners are often stuck "queued" and get cancelled ("not acquired by Runner"): just `gh run rerun <id>`; it's capacity, not code.
- Prices are never hard-coded in the UI: show StoreKit's `displayPrice` (or "…").

## CI / secrets (repo secrets, never print them)
`testflight.yml`: archive on `macos-26` + upload with altool; build number = run number. Secrets: `DIST_CERT_P12_BASE64`, `DIST_CERT_PASSWORD`, `APP_PROFILE_BASE64`, `KEYBOARD_PROFILE_BASE64`, `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64`. Profiles: "Arqam App Store" / "Arqam Keyboard App Store".

## In-app purchases (all Non-Consumable)
`com.elyas.arqam.plus` ($9.99, everything + saving your own themes) and `com.elyas.arqam.pack.<id>` for: patterns, heritage, glow, elegance, colours, gradients, botanical, tech, sport (theme packs), sounds, fonts.
TestFlight shows a "free for beta testers" unlock toggle (`betaUnlockAll`). **It must be removed from the App Store build before submitting** (App Review also runs in the sandbox and would see it).

## App Store release checklist (status as of 18 Dec 2026)
- [x] Bank details · [x] W-8BEN tax form Active (no US–Oman treaty, Part II left empty)
- [ ] Paid Apps Agreement shows Active
- [ ] Create the 12 in-app purchases (names/descriptions EN+AR prepared in the chat; see project doc)
- [ ] Remove the beta-unlock toggle from the App Store build
- [ ] Screenshots: iPhone (6.9"/Dynamic Island) + iPad 13", support URL, description/keywords EN+AR, App Privacy "Data Not Collected", age rating, encryption "No", review notes (how to add the keyboard + Full Access)
- [ ] Submit app + all IAPs together
- [ ] After release: make `eamalhajri/arqam` private, delete its `gh-pages` branch and turn its Pages off

## Open issues being investigated
- Keyboard sometimes slow to open / iPhone keyboard takes over / occasional crash. Waiting for Elyas's *Keyboard speed* screenshot (app → Full Access) and an `ArqamKeyboard…` crash report (Settings › Privacy & Security › Analytics & Improvements › Analytics Data).
