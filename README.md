# Arqam Keyboard (أرقام)

A multilingual iOS keyboard with a locked number row. On the iPhone the app is called **Arqam** (Arabic: **أرقام**) and the keyboard **Arqam Keyboard** (Arabic: **لوحة مفاتيح أرقام**). IDs: app `com.elyas.arqam`, keyboard `com.elyas.arqam.keyboard`, App Group `group.com.elyas.arqam`; signing profiles **Arqam App Store** and **Arqam Keyboard App Store**.

A custom keyboard for iPhone and iPad, in the spirit of SwiftKey:

* **13 languages:** English, Arabic (SwiftKey arrangement), Persian, Urdu, Hindi (InScript, with a shift layer), French (AZERTY), Spanish, Portuguese, German (QWERTZ), Italian, Turkish (Q, with correct i/İ ı/I capitals), Russian (ЙЦУКЕН) and Greek. Turn them on and set the swipe order in the app's *Languages* screen. All layout data is in `Shared/languages.json`, which the HTML preview also uses.
* **Suggestion bar, always the top row.** At the start of an empty line (an empty field, right after a line break, or after deleting back to the line start) it shows shortcut icons (clipboard, emoji, number type, language, settings). As soon as you type, the icons are replaced by **three word suggestions**, with the best in the middle. An **apps button** (four squares) at the right of the words brings the icons back while you type; the next key you press returns to the words.
  * Suggestions come from your own typing history first (words you use most, and which word usually follows which), then the language's most common words, then iOS's dictionary. So the bar is full from day one, in all 13 languages.
  * History is kept only on the device, and nothing is learned in password, email, web address or number fields.
  * Settings: suggestions on/off, learning on/off, and *Clear typing history*.
  * **Top bar icons** (in the app): choose which icons show — Clipboard, Emoji, Convert, Number pad, Number type, Language, Settings — and drag them into order. Everything also stays in the 🙂 key's long-press menu.
* **Clipboard.** Copied text appears as a chip in the suggestion bar and in the Clipboard panel. Pin a clip to save it permanently. In the app you can add saved clips (with the system Paste button or by typing them), delete or pin them, and choose how long copied items are kept (1 hour, 1 day, 1 week, or until deleted). Reading what you copy automatically needs Full Access. The keyboard's clipboard panel also has a system **Paste** button that always works.
* **SwiftKey-style rows.** The number row runs edge to edge. Letter keys share one width, and delete (and shift) stretch to the edge.
* **Swipe the space bar** left or right to change language. The space bar shows `‹ AR EN ›`.
* **Number types you control.** In the app's *Number types* screen you turn on any of Western Arabic (0–9), Eastern Arabic (٠–٩, in Arabic «أرقام هندية»), Persian/Urdu, Devanagari, Bengali, Gurmukhi, Gujarati, Tamil, Telugu, Kannada, Malayalam, Greek alphabetic and Roman (I II III IV … X), and drag them into order.
  * The first type is the default on the number row, and it stays the same when you switch language.
  * **Long-press any digit** to get it in your other number types.
  * **Match digits to language** (inside *Number types*) gives each language its own default digits; when it's off, the first type in the list is used for every language.
* **Long-press keys:**
  * Letters give accents and variants: ا → أ إ آ ٱ, ي → ئ ى, و → ؤ, ل → لا, e → é è ê…
  * The punctuation key next to space types `.` on a tap and shows the full list on a hold (، ؟ ! : ؛ « » …).
  * In Arabic, the ◌ً key gives the tashkeel: fatha, tanween, damma, kasra, sukun, shadda, superscript alef, tatweel.
* **Emoji key.** Tap opens all 1,870 emoji (Emoji 15.0). You swipe through them side to side, with **Most used** first, ranked by how often you use each one. The category bar follows as you swipe, and tapping a category jumps straight there. Hold it for a quick menu with Emoji, Settings, Number type, Language, and the number row on/off.
* **Symbols window with two pages, the same for every language.** The 1/2 key on the left of the delete row flips pages. Page 1: punctuation and symbols, including Arabic ، ؟ ؛ « » ٪. Page 2: brackets, currencies (€ £ $ ¥ ¢ ₹), © ® ™ § ¶ √ π ÷ × ±.
* **Number pad in your digits.** Phone, amount and PIN fields open a large 3×4 pad by themselves, using your number type. The ⇄ key switches to Western Arabic 0–9 for apps that only accept those. You can also open it by hand from the top bar or the 🙂 menu.
* **Convert numbers.** Select text, or put the cursor right after a number, then tap ⇄ in the top bar: `2026 ↔ ٢٠٢٦ ↔ ۲۰۲۶ ↔ २०२६`. Decimal and thousands separators follow along (3.5 ↔ ٣٫٥).
* **App in 5 languages:** English, Arabic (right to left), Spanish, French and German, in `Shared/Localizable.xcstrings`. The keyboard's own panels follow the iPhone's language too.
* **Full Access explained** in the app, with a live on/off status, plus a **Privacy** screen.
* **Built to be light.**
  * Key frames are cached, and only the key you press redraws.
  * Suggestions run on a background queue.
  * Word lists load per language, on first use.
  * Emoji data is freed on memory warnings, and no shadow effects are used.
* **Multi-touch typing.** Each finger is tracked separately, so fast typing doesn't drop letters. Delete repeats while held, and it's shift + double-tap for caps lock.

```
App/            container app (SwiftUI): settings, setup help, test field
Keyboard/       keyboard extension:
  KeyboardViewController.swift  entry point, text insertion, height
  KeyboardLayout.swift          key frames (edge-to-edge rows), popup geometry
  TouchEngine.swift             multi-touch: taps, long-press popups, space swipe, delete repeat
  KeyboardView.swift            draws keys and popups
  EmojiPanel.swift              emoji panel + in-keyboard settings / number type / language panels
  SuggestionBar.swift           suggestion bar / toolbar and the clipboard panel
  WordPredictor.swift           learns words + next words, suggests completions
  Words/words-<language>.json   1,400 most common words per language, from wordfreq
                                (github.com/rspeer/wordfreq; word lists CC BY-SA 4.0, credit: Robyn Speer)
  EmojiSearch/emoji-search-<language>.json  emoji names and keywords for search, from Unicode CLDR
                                annotations (unicode.org/cldr; Unicode License v3)
  emoji-tones.json              emoji that support skin tones, from unicode-emoji-json (MIT)
  emoji.json                    emoji data (unicode-emoji-json, MIT)
Shared/         compiled into both: NumeralSystem, KeyboardLanguage (+ languages.json), SettingsStore, ClipboardStore
Support/        Info.plists and entitlements
project.yml     XcodeGen spec (the .xcodeproj is generated on the Mac in CI)
.github/workflows/testflight.yml   builds on a cloud Mac and uploads to TestFlight
scripts/signing-from-linux.sh      makes certificates with openssl and sets GitHub secrets
```

To add a language, add a case to `KeyboardLanguage` with its rows and native digits. To add a digit set, add a case to `NumeralSystem`; most only need the Unicode code point of their zero.

---

## Getting it onto TestFlight from Linux

You can't build an iOS app on Linux, because Xcode only runs on macOS. The pipeline here does every step from Linux and rents a Mac only for the build:

```
Linux (you) ──git push / gh workflow run──▶ GitHub Actions macos-26 runner
                                             xcodegen → xcodebuild archive → export IPA
                                             → altool upload ──▶ App Store Connect ──▶ TestFlight on your iPhone/iPad
```

What you need: a paid **Apple Developer Program** membership, a GitHub repo (macOS minutes are free on public repos and billed on private ones), plus `git`, `gh` and `openssl` on Linux.

### 1. Choose your IDs (once)
```bash
# replace com.example.arqam everywhere with your own reverse-DNS ID
grep -rl 'com.example.arqam' . --exclude-dir=.git --exclude=README.md | xargs sed -i 's/com\.example\.arqam/com.yourname.arqam/g'
```
This also renames the App Group (`group.com.yourname.arqam`) and the keyboard ID (`com.yourname.arqam.keyboard`).

### 2. Apple Developer portal (in a browser on Linux), developer.apple.com → Certificates, IDs & Profiles
1. **Identifiers → App Groups → +** → `group.com.yourname.arqam`
2. **Identifiers → App IDs → +** → `com.yourname.arqam`. Turn on **App Groups**, then Configure and tick the group.
3. Do the same for `com.yourname.arqam.keyboard` (App Groups on, same group).
4. **Certificates → + → Apple Distribution.** For the CSR, run on Linux:
   `./scripts/signing-from-linux.sh csr`, upload `signing/dist.certSigningRequest`, download `distribution.cer`, then run
   `./scripts/signing-from-linux.sh p12 ~/Downloads/distribution.cer`
5. **Profiles → + → App Store Connect.** Create two profiles with exactly these names (the project expects them):
   * `Arqam App Store` → App ID `com.yourname.arqam`
   * `Arqam Keyboard App Store` → App ID `com.yourname.arqam.keyboard`

   Download both `.mobileprovision` files.

### 3. App Store Connect, appstoreconnect.apple.com
1. **Apps → + New App** → iOS, name **"Arqam Keyboard"** (it must be unique on the App Store), bundle ID `com.yourname.arqam`.
2. **Users and Access → Integrations → App Store Connect API → +** → role **App Manager**. Download `AuthKey_XXXX.p8` (you can download it only once) and note the **Key ID** and **Issuer ID**.
3. Note your **Team ID** (developer.apple.com → Membership).

### 4. Store the secrets and run the build
```bash
gh auth login
git init && git add . && git commit -m "Arqam"
gh repo create arqam --private --source=. --push
./scripts/signing-from-linux.sh secrets     # sets the 8 secrets
gh workflow run testflight.yml               # or just push to main
gh run watch                                 # follow the build from your terminal
```
Secrets used: `APPLE_TEAM_ID, DIST_CERT_P12_BASE64, DIST_CERT_PASSWORD, APP_PROFILE_BASE64, KEYBOARD_PROFILE_BASE64, ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8_BASE64`.

Each run uses the GitHub run number as the build number, so uploads never clash.

### 5. Install on your iPhone/iPad
1. App Store Connect → your app → **TestFlight**. Processing usually takes 5–30 minutes. `ITSAppUsesNonExemptEncryption=NO` is already set, so you won't get the export-compliance question.
2. **Internal Testing → + group → add yourself** (and up to 100 team members). External testers need a short Beta App Review first.
3. Install **TestFlight** from the App Store on the device, accept the invite, and install Arqam.
4. On the device: **Settings → General → Keyboard → Keyboards → Add New Keyboard → Arqam**, then tap Arqam → **Allow Full Access**.
5. Open any text field, long-press 🌐 and choose Arqam.

### Troubleshooting
| Symptom | Fix |
|---|---|
| `No profile for team … matching 'Arqam App Store'` | The profile name in the portal must match `project.yml` and `ci/ExportOptions.plist` exactly. |
| `MAC verification failed` / p12 import error | Re-create the p12 with the script. It uses `-legacy`, which macOS needs. |
| `Provisioning profile doesn't include the App Groups entitlement` | Turn on App Groups for **both** App IDs, then regenerate **both** profiles. |
| Upload rejected: "bundle version already used" | Re-run the workflow. The build number is the run number. |
| Settings changed in the app don't reach the keyboard | Turn on Full Access. Without it, iOS can block the keyboard from reading the shared App Group. |

## Notes and limits
* **Full Access.** `RequestsOpenAccess` is `YES` so the keyboard can read the app's settings. iOS shows users a privacy notice for this. The keyboard sends nothing over the network. If you'd rather not ask for Full Access, set it to `NO`: the in-keyboard `١٢٣` key still saves the choice locally.
* **iOS limits for every third-party keyboard.** Custom keyboards don't appear in password fields, phone-pad fields, or some secure inputs, where iOS swaps in the system keyboard.
* **Greek digits.** Modern Greek writing uses Western `0–9`. The "Greek alphabetic" option gives the traditional letter numerals (αʹ = 1 … ιʹ = 10), which have no zero.
* **Indian numbering.** The Devanagari and Bengali options change the digit glyphs. Lakh/crore grouping (1,00,000) is a formatting rule, not a key, and could be added as a smart-format feature later.
* **Possible next steps toward SwiftKey:** a suggestion bar (`UITextChecker` / `requestSupplementaryLexicon`), long-press accent popups, swipe typing, keyboard themes, key-press sound (`UIInputViewAudioFeedback`), and a one-handed mode on iPad.

## Before the App Store
* Privacy policy (English and Arabic): lives in the public repo `eamalhajri/arqam-privacy` and is served at https://eamalhajri.github.io/arqam-privacy/
* `docs/APP_STORE_PRIVACY.md`: the exact answers for App Store Connect (App Privacy → "Data Not Collected"), notes for the App Review team, and the guideline 4.4.1 checklist.
* Put the hosted policy address in `Shared/AppInfo.swift` → `privacyPolicyURL`.

### Fonts (Font Pack)
Cairo, Tajawal, Noto Kufi Arabic, Reem Kufi, El Messiri, Amiri, Aref Ruqaa, Lalezar and Changa from
[Google Fonts](https://github.com/google/fonts), under the SIL Open Font License 1.1 (licences in
`docs/font-licenses/`).

### In-app purchases
Non-consumable products to create in App Store Connect: `com.elyas.arqam.plus` and
`com.elyas.arqam.pack.<id>` for patterns, heritage, glow, elegance, colours, gradients, botanical,
tech, sport, sounds and fonts. TestFlight testers can unlock everything for free from the buy screen.
