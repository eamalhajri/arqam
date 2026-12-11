# App Store Connect: privacy answers for Arqam

Use these when you create the app in App Store Connect. They match how the code works today: no network access, no analytics, everything stays on the device. If you ever add a server, analytics or a crash reporter that sends data, these answers must change.

## 1. Privacy Policy URL (App Information › Privacy Policy URL)
Host `docs/privacy-policy.html` for free with GitHub Pages:

```bash
gh repo edit --enable-pages 2>/dev/null || true
gh api -X POST repos/{owner}/{repo}/pages -f "source[branch]=main" -f "source[path]=/docs"
# the page will be at  https://<your-github-name>.github.io/<repo>/privacy-policy.html
```
Before publishing, fill in the `[publication date]`, `[your name]` and `[your email]` placeholders in the page. Then put the same address in `Shared/AppInfo.swift` → `privacyPolicyURL`.

## 2. App Privacy ("nutrition label")
App Store Connect › your app › App Privacy › Get Started

| Question | Answer |
|---|---|
| Do you or your third-party partners collect data from this app? | **No, we do not collect data from this app** |

Result shown on the App Store: **"Data Not Collected"**.

Why this is correct: "collect" means data leaves the device. Arqam stores its settings, word counts and clips only on the device, and has no network code. Apple's definition: data processed only on the device is not "collected".

## 3. Other answers you'll be asked

| Where | Question | Answer |
|---|---|---|
| App Information | Content rights: does the app contain third-party content? | **No** (emoji are the system font; word lists are open data, credited in the app's About/README) |
| Age Rating | All content questions | **None** → rated 4+ |
| Age Rating | Unrestricted web access | **No** |
| Export Compliance | Uses encryption? | Already answered in the build: `ITSAppUsesNonExemptEncryption = NO` |
| App Review Information | Notes for the reviewer | Paste the text below |

### Notes for the App Review team (paste as-is)
> Arqam is a custom keyboard. To test: install, then Settings › General › Keyboard › Keyboards › Add New Keyboard › Arqam. Open any text field and switch to Arqam with the globe key.
> Full Access is optional. It's used only to read copied text for the keyboard's clipboard feature, and to share settings and saved clips between the app and the keyboard (App Group). All typing features work without it. The keyboard has no network access and collects no data. Word suggestions are learned and stored on the device only, and never in secure, email, URL or number fields.

## 4. Guideline 4.4.1 checklist (keyboard extensions)
- [x] Provides keyboard input (letters, numbers, symbols) without Full Access
- [x] Has a way to switch to the next keyboard (globe key appears when iOS asks for it)
- [x] Works without network access and without Full Access
- [x] Collects user activity only to improve the keyboard on the device (word counts), and never sends it anywhere
- [x] No ads, and doesn't launch other apps
