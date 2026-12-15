# Adding features to Arqam safely

These rules protect people's existing settings and their privacy whenever a new build ships.

## Settings: never break saved data

All settings live in one `KeyboardSettings` value (`Shared/SettingsStore.swift`), saved as JSON
under `keyboardSettings.v2`, in both the App Group (shared with the app) and the keyboard's own storage.

To add a setting:

1. Add a `var` with a sensible default to `KeyboardSettings`.
2. Add its name to `CodingKeys`.
3. Read it in `init(from:)` with `value(.name, name)`, or with `list(.name, name)` for a list of enum values.

That's all. Older saved data has no value for it, so it takes the default. Nothing else changes, and you don't need a version bump.

Only when a new build must change values the user already saved (rename, split or reset something):

1. Increase `KeyboardSettings.currentSchema`.
2. Add one step to `migrated()`: `if s.schemaVersion < N { … }`.
3. Change only what you must. Keep the user's own choices.

Never:

- rename an existing `CodingKeys` name or the storage key (`keyboardSettings.v2`);
- change the raw value of an existing enum case (`case ocean` is saved as `"ocean"`);
- reuse a removed case name for something else.

Removing an option is safe. The decoder skips values it no longer knows, and a removed field is simply ignored.

## Other stored data

| Data | Where | Key |
|---|---|---|
| Clipboard clips | App Group | `ClipboardStore` |
| Learned words | keyboard's Application Support | `WordPredictor` files |
| Emoji recents and counts | keyboard's UserDefaults | `recentEmoji.v1`, `emojiCounts.v1` |

A new kind of data gets its own new key or file name, ending in `.v1`. Never change the format of an existing one in place. Write a new `.v2`, read the old one once to convert it, then remove the old one.

## Privacy rules (App Store "Data Not Collected")

- No network code: no `URLSession`, analytics, crash SDKs or ads in the app or the keyboard.
- Everything stays on the device: App Group or the extension's own containers.
- Never learn from secure, email, URL or number fields (`canLearn` in `KeyboardViewController`).
- A feature that needs Full Access must still let the keyboard type without it, and must say so in the app.
- Every new kind of stored data must be wiped by deleting the app, and listed in `PrivacyView`
  and in the policy page (`index.html` in the eamalhajri/arqam-privacy repo).

If a future feature ever needs the internet, the App Store privacy answers, the privacy policy and the
Full Access explanation must all be updated before release.
