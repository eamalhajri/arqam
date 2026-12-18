import Foundation
import CoreGraphics
import Combine

enum ShiftState { case off, on, locked }

/// What fills the keyboard area.
enum KeyboardPanel: Equatable { case keys, emoji, clipboard, settings, numberTypes, languages }

/// Number pad modes: picked from the field's keyboard type, or opened by hand.
enum PadMode: Equatable { case number, decimal, phone, manual }

enum KeyAction {
    case insert(String)
    case backspace
    case space
    case returnKey
    case shift
    case toggleSymbols
    case switchLanguage(forward: Bool)
    case nextKeyboard                  // system globe key
    case digitVariant(NumeralSystem, Int)
    case showPanel(KeyboardPanel)
    case toggleNumberRow
    case acceptSuggestion(String)
    case pasteClip(ClipItem)
    case openNumberPad
    case openApp                       // the Arqam app's settings
    case insertEmoji(String)           // an emoji from search results (always goes into the text)
    case dismissKeyboard               // puts the keyboard away
    case pasteText(String)             // from iOS's Paste button: types it and keeps it in the clipboard list
    case startEmojiSearch
    case endEmojiSearch                // back to the emoji panel
}

/// The long-press strip currently on screen.
struct KeyPopup: Equatable {
    let keyID: String
    let options: [PopupOption]
    var selected: Int
    let geometry: KeyboardLayout.PopupGeometry

    static func == (a: KeyPopup, b: KeyPopup) -> Bool {
        a.keyID == b.keyID && a.selected == b.selected && a.options == b.options
    }
}

/// What the fingers are doing right now. Watched only by the key faces and pop-ups.
final class TouchState: ObservableObject {
    @Published var pressedKeys: Set<String> = []
    @Published var popup: KeyPopup?
    @Published var spaceSwipeOffset: CGFloat = 0
}

/// Observable state that drives the SwiftUI keyboard.
final class KeyboardState: ObservableObject {
    @Published private(set) var settings: KeyboardSettings
    @Published var shift: ShiftState = .off
    @Published var showingSymbols = false
    @Published var symbolPage = 1
    @Published var needsGlobeKey = false
    @Published var panel: KeyboardPanel = .keys
    /// Keys held down, the long-press strip and the space-bar swipe. Kept in their own object
    /// because they change twice on every key press: only the key faces watch them, so a press
    /// no longer redraws the whole keyboard (top bar, panels) as it did.
    let touch = TouchState()
    @Published private(set) var recentEmoji: [String]
    /// How often each emoji was used; "Most used" is ranked by this.
    @Published private(set) var emojiCounts: [String: Int]
    @Published var suggestions: [String] = []
    /// True when the current line has text before the cursor: the bar then shows words instead of icons.
    @Published var hasText = false
    /// While typing, the apps button at the right of the words swaps them for the icons.
    /// Typing the next character brings the words back.
    @Published var toolsWhileTyping = false
    @Published private(set) var clips: [ClipItem] = []
    /// A clip copied in the last few minutes, offered as the first suggestion (like SwiftKey).
    @Published var freshClip: ClipItem?
    /// Something new was copied (seen without reading it); the bar offers iOS's Paste button.
    @Published var clipWaiting = false
    /// The emoji in the suggestion bar is one you've used after this word: tapping keeps the word.
    var emojiKeepsWord = false
    @Published var hasFullAccess = false

    // Number pad
    @Published var padMode: PadMode? { didSet { if padMode != oldValue { onSettingsChange?() } } }
    /// Temporary switch on the pad between the chosen digits and Western Arabic 0–9.
    @Published var padWestern = false
    /// The user closed the pad in this field: don't reopen it until the field changes.
    var padDismissed = false

    /// Digits the number pad types.
    var padDigits: [String] { padWestern ? NumeralSystem.western.digits : digits }

    private static let recentKey = "recentEmoji.v1"
    private static let countsKey = "emojiCounts.v1"

    init() {
        settings = SettingsStore.load()
        recentEmoji = UserDefaults.standard.stringArray(forKey: Self.recentKey) ?? []
        emojiCounts = (UserDefaults.standard.dictionary(forKey: Self.countsKey) as? [String: Int]) ?? [:]
        prepareLook()
    }

    func reload() {
        settings = SettingsStore.load()
        prepareLook()
    }

    /// Re-reads the settings if they were changed elsewhere (the app). Returns true if they changed.
    @discardableResult
    func reloadIfChanged() -> Bool {
        let fresh = SettingsStore.load()
        guard fresh != settings else { return false }
        settings = fresh
        prepareLook()
        return true
    }

    /// Bumped when a theme picture or key font becomes ready, so the keyboard redraws once.
    @Published private(set) var lookVersion = 0
    private static let lookQueue = DispatchQueue(label: "arqam.look", qos: .userInitiated)

    /// Loads the chosen theme picture, key font and key sound in the background. Drawing only
    /// uses what is ready, so the keys always respond, even the moment the keyboard opens.
    func prepareLook() {
        let s = settings
        KeySounds.preload(KeySounds.current(s))
        Self.lookQueue.async { [weak self] in
            let newPicture = BackgroundImages.preload(s)
            var newFont = false
            if let f = KeyFonts.chosen(s), KeyFonts.readyName(f) == nil { newFont = KeyFonts.register(f) != nil }
            guard newPicture || newFont else { return }
            DispatchQueue.main.async { self?.lookVersion += 1 }
        }
    }

    /// The screen's long side in points, set by the controller (sizes the keys when Automatic).
    @Published var screenHeight: CGFloat = 844

    func metrics(isPad: Bool, compactHeight: Bool) -> KeyboardMetrics {
        KeyboardMetrics(isPad: isPad, compactHeight: compactHeight, screenHeight: screenHeight,
                        autoSize: settings.autoKeyboardHeight, size: settings.keyboardSize)
    }

    var language: KeyboardLanguage { settings.currentLanguage }
    var rowSystem: NumeralSystem { settings.rowSystem(for: language) }
    var digits: [String] { rowSystem.digits }

    /// Rows shown between the number row and the bottom row.
    var mainRows: [[String]] {
        if showingSymbols {
            // No number row: a compact three-row page with the digits on top (same height as letters).
            if !numberRowShown { return language.compactSymbolRows(page: symbolPage, digits: digits) }
            return language.symbolRows(page: symbolPage)
        }
        guard language.hasShift, shift != .off else { return language.rows }
        return language.shiftedRows
    }

    var visibleRowCount: Int {
        mainRows.count + 1 + (numberRowShown ? 1 : 0)
    }

    /// The number row hides while searching emoji: the search rows take its place, so the keyboard
    /// keeps its height (iOS doesn't always let a keyboard grow while it's on screen).
    var numberRowShown: Bool { settings.showNumberRow && !isSearchingEmoji }

    /// The suggestion bar shows whenever suggestions or the clipboard are on (not on the number pad),
    /// and always while searching emoji (it holds the results).
    var showsBar: Bool { ((settings.suggestionsOn || settings.clipboardOn) && padMode == nil) || isSearchingEmoji }

    // MARK: Emoji search

    /// The search text while searching emoji; nil when not searching. While searching, the letter
    /// keys type into this instead of the app.
    @Published var emojiQuery: String? = nil
    @Published var emojiResults: [String] = []
    var isSearchingEmoji: Bool { emojiQuery != nil && padMode == nil }

    // MARK: Layout cache (computing key frames once per change, not on every key press)

    private struct LayoutKey: Equatable {
        let width: CGFloat
        let metrics: KeyboardMetrics
        let settings: KeyboardSettings
        let shift: ShiftState
        let symbols: Bool
        let page: Int
        let globe: Bool
        let pad: PadMode?
        let padWestern: Bool
        let searching: Bool
    }
    private var cachedLayout: (key: LayoutKey, result: KeyboardLayout.Result)?

    func layout(width: CGFloat, m: KeyboardMetrics) -> KeyboardLayout.Result {
        var keySettings = settings
        keySettings.updatedAt = .distantPast          // timestamps don't change the layout
        let key = LayoutKey(width: width, metrics: m, settings: keySettings, shift: shift,
                            symbols: showingSymbols, page: symbolPage, globe: needsGlobeKey,
                            pad: padMode, padWestern: padWestern, searching: isSearchingEmoji)
        if let cached = cachedLayout, cached.key == key { return cached.result }
        let result = KeyboardLayout.build(for: self, width: width, m: m)
        cachedLayout = (key, result)
        return result
    }

    func purgeCaches() { cachedLayout = nil }

    // MARK: - Mutations

    func switchLanguage(forward: Bool) {
        let langs = settings.enabledLanguages
        guard langs.count > 1, let i = langs.firstIndex(of: language) else { return }
        let next = (i + (forward ? 1 : langs.count - 1)) % langs.count
        update { $0.currentLanguage = langs[next] }
        shift = .off
        showingSymbols = false
    }

    func selectLanguage(_ lang: KeyboardLanguage) {
        update { $0.currentLanguage = lang }
        shift = .off
        showingSymbols = false
    }

    func setRowSystem(_ system: NumeralSystem) {
        let lang = language
        update { $0.setRowSystem(system, for: lang) }
    }

    func toggleNumberRow() { update { $0.showNumberRow.toggle() } }
    func setMatchLanguage(_ on: Bool) { update { $0.matchLanguage = on } }

    func setSuggestionsOn(_ on: Bool) { update { $0.suggestionsOn = on }; if !on { suggestions = [] } }
    func setLearnWords(_ on: Bool) { update { $0.learnWords = on } }
    func setClipboardOn(_ on: Bool) { update { $0.clipboardOn = on } }

    // MARK: Clipboard

    func reloadClips() { clips = ClipboardStore.load(retention: settings.clipRetention) }

    func addClip(_ text: String) {
        clips = ClipboardStore.add(text, retention: settings.clipRetention)
    }

    func togglePin(_ item: ClipItem) {
        clips = ClipboardStore.setPinned(item.id, !item.pinned, retention: settings.clipRetention)
    }

    func deleteClip(_ item: ClipItem) {
        clips = ClipboardStore.delete(item.id, retention: settings.clipRetention)
        if freshClip?.id == item.id { freshClip = nil }
    }

    func clearRecentClips() {
        clips = ClipboardStore.clearRecent(retention: settings.clipRetention)
        freshClip = nil
    }

    func noteEmoji(_ emoji: String) {
        var list = recentEmoji.filter { $0 != emoji }
        list.insert(emoji, at: 0)
        recentEmoji = Array(list.prefix(32))
        UserDefaults.standard.set(recentEmoji, forKey: Self.recentKey)
        emojiCounts[emoji, default: 0] += 1
        if emojiCounts.count > 300 {   // keep the store small
            emojiCounts = Dictionary(uniqueKeysWithValues: emojiCounts.sorted { $0.value > $1.value }.prefix(200).map { ($0.key, $0.value) })
        }
        UserDefaults.standard.set(emojiCounts, forKey: Self.countsKey)
    }

    /// Up to 32 emoji, most used first (ties: most recent first).
    var mostUsedEmoji: [String] {
        let recency = Dictionary(uniqueKeysWithValues: recentEmoji.enumerated().map { ($1, $0) })
        return emojiCounts.keys.sorted {
            let a = emojiCounts[$0] ?? 0, b = emojiCounts[$1] ?? 0
            return a != b ? a > b : (recency[$0] ?? .max) < (recency[$1] ?? .max)
        }.prefix(32).map { $0 }
    }

    /// Called on every key touch-down (sound / vibration).
    var onKeyDown: ((KeySpec.Kind) -> Void)?

    /// Called after any settings change made inside the keyboard (the controller resizes).
    var onSettingsChange: (() -> Void)?

    private func update(_ change: (inout KeyboardSettings) -> Void) {
        var s = settings
        change(&s)
        settings = SettingsStore.save(s)
        prepareLook()
        onSettingsChange?()
    }
}
