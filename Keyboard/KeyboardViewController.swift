import UIKit
import SwiftUI
import AudioToolbox
import os

/// Principal class of the keyboard extension (see Keyboard-Info.plist).
final class KeyboardViewController: UIInputViewController {

    private let state = KeyboardState()
    private lazy var engine = TouchEngine(state: state) { [weak self] action in self?.handle(action) }
    private var host: UIHostingController<KeyboardView>?
    private var heightConstraint: NSLayoutConstraint?
    /// One shared predictor and queue for the whole keyboard process (see WordPredictor).
    private let predictor = WordPredictor.shared
    private let predictorQueue = WordPredictor.queue
    private var hostObserver: NSObjectProtocol?
    private var suggestionRequest = 0
    /// The newest suggestion request, readable from the predictor queue, so work for keys
    /// already typed past is skipped instead of piling up while typing fast.
    private let latestSuggestion = OSAllocatedUnfairLock(initialState: 0)
    private var lastKeyboardType: UIKeyboardType?
    private let pasteboardCountKey = "lastPasteboardChangeCount"
    private lazy var haptic = UIImpactFeedbackGenerator(style: .light)

    // Timing of this opening (TestFlight diagnostics, see OpenTiming).
    private static var openedBefore = false
    private var loadedAt: Date?
    private var prepareStart = Date()
    private var prepareEnd = Date()

    override func viewDidLoad() {
        super.viewDidLoad()
        loadedAt = Date()

        let root = KeyboardView(state: state, engine: engine) { [weak self] action in
            self?.handle(action)
        }
        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
        self.host = host

        state.onSettingsChange = { [weak self] in self?.updateHeight() }
        state.onKeyDown = { [weak self] kind in self?.keyFeedback(kind) }
        hostObserver = NotificationCenter.default.addObserver(forName: .NSExtensionHostWillResignActive, object: nil,
                                                              queue: .main) { [weak self] _ in self?.hostLeaving = true }
        // Back in an app after changing settings in Arqam (e.g. number row off): the keyboard may
        // still be loaded from before, so re-read the settings and resize right away.
        activeObserver = NotificationCenter.default.addObserver(forName: .NSExtensionHostDidBecomeActive, object: nil,
                                                                queue: .main) { [weak self] _ in self?.settingsMayHaveChanged() }
        SettingsSignal.observe { [weak self] in self?.settingsMayHaveChanged() }

        let height = view.heightAnchor.constraint(equalToConstant: 260)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heightConstraint = height
    }

    deinit {
        if let hostObserver { NotificationCenter.default.removeObserver(hostObserver) }
        if let activeObserver { NotificationCenter.default.removeObserver(activeObserver) }
        clipboardTimer?.invalidate()
    }

    private var activeObserver: NSObjectProtocol?

    private func settingsMayHaveChanged() {
        if state.reloadIfChanged() { updateHeight() }
        captureClipboard()             // back from another app: something may have been copied there
    }

    /// Only what the first picture of the keyboard needs runs before it shows. Everything else
    /// (clipboard, saved clips, vibration, Full Access note) waits until it is on screen, because
    /// the clipboard and shared-settings calls go through other system services and can be slow.
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        prepareStart = Date()
        state.reloadIfChanged()      // pick up changes made in the container app (already read once at start)
        let full = hasFullAccess
        if state.hasFullAccess != full { state.hasFullAccess = full }
        state.panel = .keys
        state.padDismissed = false
        updateNumberPad()
        updateHeight()
        // Reading the text in the app (for Shift and suggestions) is a call to that app: done just
        // after, so the keyboard can show without waiting for the app's answer.
        scheduleTextSync()
        prepareEnd = Date()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        recordOpening()
        if state.settings.keyVibration && hasFullAccess { haptic.prepare() }
        let clearedAt = state.settings.historyClearedAt
        predictorQueue.async { [predictor] in predictor.applyClear(since: clearedAt) }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.state.reloadClips()
            self.captureClipboard()
            self.startClipboardWatch()
        }
    }

    private func recordOpening() {
        guard OpenTiming.isTestFlight else { return }
        let now = Date()
        let cold = !Self.openedBefore
        Self.openedBefore = true
        var startMs = 0
        if cold, let started = OpenTiming.processStart(), let loadedAt {
            startMs = Int(loadedAt.timeIntervalSince(started) * 1000)
        }
        OpenTiming.record(.init(date: now, cold: cold, startMs: startMs,
                                prepareMs: Int(prepareEnd.timeIntervalSince(prepareStart) * 1000),
                                showMs: Int(now.timeIntervalSince(prepareEnd) * 1000),
                                memoryMB: OpenTiming.memoryMB()))
    }

    /// Text copied while the keyboard stays open (e.g. long-press › Copy in WhatsApp) never
    /// triggers viewWillAppear, so the clipboard's change counter is checked once a second
    /// while the keyboard is visible. Reading the counter is silent: it never reads the text.
    private var clipboardTimer: Timer?
    private func startClipboardWatch() {
        clipboardTimer?.invalidate()
        guard state.settings.clipboardOn, hasFullAccess else { return }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.captureClipboard() }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        clipboardTimer = t
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        engine.cancelAll()
        clipboardTimer?.invalidate(); clipboardTimer = nil
        hostLeaving = true
        if state.emojiQuery != nil { state.emojiQuery = nil }   // next time the keyboard opens normally
        predictorQueue.async { [predictor] in predictor.save() }
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        // Keyboards get very little memory: drop everything that can be rebuilt.
        EmojiGroup.purge()
        EmojiSearch.shared.purge()
        state.purgeCaches()
        predictorQueue.async { [predictor] in predictor.purgeCaches(); predictor.save() }
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        if state.needsGlobeKey != needsInputModeSwitchKey {
            state.needsGlobeKey = needsInputModeSwitchKey
        }
        if let screen = view.window?.windowScene?.screen.bounds {
            let long = max(screen.width, screen.height)
            if long > 0, state.screenHeight != long { state.screenHeight = long; updateHeight() }
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateHeight()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        updateNumberPad()
        scheduleTextSync()
    }

    // MARK: - Actions

    private func handle(_ action: KeyAction) {
        // While searching emoji, typing goes into the search, not into the app.
        if state.isSearchingEmoji, handleEmojiSearch(action) { return }

        // Typing closes the icons opened with the apps button, so the words come back.
        switch action {
        case .insert, .backspace, .space, .returnKey, .acceptSuggestion, .digitVariant, .pasteClip,
             .showPanel, .openNumberPad:
            if state.toolsWhileTyping { state.toolsWhileTyping = false }
        default:
            break
        }

        switch action {
        case .insert(let text):
            // Punctuation ends a word: learn it first.
            if let c = text.first, !WordContext.isWordCharacter(c), !c.isNumber { learnCurrentWord() }
            state.freshClip = nil          // typing replaces the "just copied" chip with suggestions
            if state.clipWaiting { state.clipWaiting = false }
            textDocumentProxy.insertText(text)
            if state.shift == .on { state.shift = .off }

        case .digitVariant(let system, let index):
            textDocumentProxy.insertText(system.digits[index])   // types that digit only; the row stays as it is

        case .backspace:
            textDocumentProxy.deleteBackward()
            scheduleTextSync()

        case .space:
            learnCurrentWord()
            textDocumentProxy.insertText(" ")
            scheduleTextSync()

        case .returnKey:
            learnCurrentWord()
            textDocumentProxy.insertText("\n")
            scheduleTextSync()

        case .acceptSuggestion(let word) where Self.isEmoji(word):
            // Emoji suggestion: replaces the word being typed (like the iPhone), or follows the
            // word just finished.
            let (partial, _) = WordContext.split(textDocumentProxy.documentContextBeforeInput ?? "")
            learnEmoji(word)
            if state.emojiKeepsWord {
                // One you've used after this word before: keep the word, add the emoji after it.
                if !partial.isEmpty { learnCurrentWord(); textDocumentProxy.insertText(" ") }
            } else {
                for _ in 0..<deleteCount(for: partial) { textDocumentProxy.deleteBackward() }
            }
            textDocumentProxy.insertText(word + " ")
            state.noteEmoji(word)
            if state.shift == .on { state.shift = .off }

        case .acceptSuggestion(let word):
            let (partial, previous) = WordContext.split(textDocumentProxy.documentContextBeforeInput ?? "")
            for _ in 0..<deleteCount(for: partial) { textDocumentProxy.deleteBackward() }
            textDocumentProxy.insertText(word + " ")
            if state.settings.learnWords && canLearn {
                let lang = state.language
                predictorQueue.async { [predictor] in predictor.learn(word, after: previous, language: lang) }
            }
            if state.shift == .on { state.shift = .off }

        case .pasteClip(let item):
            textDocumentProxy.insertText(item.text)
            state.freshClip = nil
            if state.panel == .clipboard { state.panel = .keys }

        case .shift:
            break   // handled in TouchEngine

        case .toggleSymbols:
            state.showingSymbols.toggle()
            state.symbolPage = 1
            updateHeight()

        case .switchLanguage(let forward):
            state.switchLanguage(forward: forward)
            updateHeight()
            scheduleTextSync()

        case .nextKeyboard:
            advanceToNextInputMode()

        case .showPanel(let panel):
            engine.cancelAll()
            if panel == .clipboard { captureClipboard() }
            state.panel = panel

        case .openNumberPad:
            engine.cancelAll()
            state.panel = .keys
            state.padWestern = state.settings.padDigits == .western
            state.padMode = .manual
            updateHeight()

        case .insertEmoji(let e):
            insertEmoji(e)

        case .dismissKeyboard:
            engine.cancelAll()
            dismissKeyboard()

        case .pasteText(let text):
            textDocumentProxy.insertText(text)
            state.clipWaiting = false
            if state.settings.clipboardOn, text.count <= ClipboardStore.maxClipLength { state.addClip(text) }
            if state.panel == .clipboard { state.panel = .keys }

        case .startEmojiSearch:
            engine.cancelAll()
            state.emojiQuery = ""
            state.emojiResults = []
            state.shift = .off
            state.showingSymbols = false
            state.panel = .keys
            updateHeight()

        case .endEmojiSearch:
            state.emojiQuery = nil
            updateHeight()

        case .openApp:
            engine.cancelAll()
            openAppChecked()

        case .toggleNumberRow:
            state.toggleNumberRow()
            updateHeight()
        }
        scheduleTextSync()
    }

    // MARK: - Suggestions

    /// Don't learn from passwords-like or special fields.
    private var canLearn: Bool {
        if textDocumentProxy.isSecureTextEntry == true { return false }
        switch textDocumentProxy.keyboardType ?? .default {
        case .URL, .emailAddress, .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad: return false
        default: return true
        }
    }

    private func learnCurrentWord() {
        guard state.settings.learnWords, canLearn else { return }
        let (partial, previous) = WordContext.split(textDocumentProxy.documentContextBeforeInput ?? "")
        guard !partial.isEmpty else { return }
        let lang = state.language
        predictorQueue.async { [predictor] in predictor.learn(partial, after: previous, language: lang) }
    }

    // MARK: - After each key

    private var syncPending = false

    /// Reading the text before the cursor is a call to the app being typed in, which is slow.
    /// So the follow-up work after a key (Shift, suggestions) runs once per burst of keys, with
    /// one read, instead of several reads after every key.
    private func scheduleTextSync() {
        guard !syncPending else { return }
        syncPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.syncPending = false
            self.syncWithText()
        }
    }

    private func syncWithText() {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        autoCapitalize(before)
        refreshSuggestions(before)
    }

    private func refreshSuggestions(_ before: String) {
        // Icons at the start of an empty line (empty field, right after a line break,
        // or deleted back to the line start); words as soon as the line has text.
        let hasText = !before.isEmpty && !before.hasSuffix("\n")
        if state.hasText != hasText { state.hasText = hasText }
        guard state.settings.suggestionsOn, state.panel == .keys, state.padMode == nil, canLearn, hasText else {
            if !state.suggestions.isEmpty { state.suggestions = [] }
            return
        }
        // Always three words: history first, then the language's most common words.
        let (partial, previous) = WordContext.split(before)
        let lang = state.language
        let emojiLang = lang.code.lowercased()
        let emojiWord = partial.isEmpty ? (previous ?? "") : partial
        suggestionRequest += 1
        let request = suggestionRequest
        let latest = latestSuggestion
        latest.withLock { $0 = request }
        predictorQueue.async { [weak self, predictor] in
            guard latest.withLock({ $0 }) == request else { return }      // a newer key is already queued
            var list = predictor.suggestions(prefix: partial, previous: previous, language: lang)
            // Like the iPhone: a word that names an emoji ("love", "قلب") also offers the emoji,
            // in the last of the three places.
            // Your own habit first (the emoji you use after this word), else the emoji it names.
            let learned = predictor.learnedEmoji(after: emojiWord, language: lang)
            let emoji = learned ?? EmojiSearch.shared.suggestion(for: emojiWord, language: emojiLang)
            DispatchQueue.main.async {
                guard let self, request == self.suggestionRequest else { return }   // a newer keystroke won
                self.state.emojiKeepsWord = learned != nil
                if let emoji {
                    let shown = learned ?? EmojiTones.display(emoji)
                    if list.count >= 3 { list[2] = shown } else { list.append(shown) }
                }
                if list != self.state.suggestions { self.state.suggestions = list }
            }
        }
    }

    /// How many deleteBackward() calls remove the partial word. Indic scripts delete
    /// one code point at a time (so a matra can be removed alone); others one character.
    private func deleteCount(for partial: String) -> Int {
        state.language == .hindi ? partial.unicodeScalars.count : partial.count
    }

    // MARK: - Number pad

    /// Opens the pad by itself in number-only fields, and closes it when moving to a text field.
    private func updateNumberPad() {
        let type = textDocumentProxy.keyboardType ?? .default
        if type != lastKeyboardType { state.padDismissed = false; lastKeyboardType = type }
        let auto: PadMode?
        switch type {
        case .numberPad, .asciiCapableNumberPad: auto = .number
        case .decimalPad:                        auto = .decimal
        case .phonePad, .namePhonePad:           auto = .phone
        default:                                 auto = nil
        }
        if let auto, state.settings.autoNumberPad, !state.padDismissed {
            if state.padMode != auto {
                state.padWestern = state.settings.padDigits == .western
                state.padMode = auto
            }
        } else if auto == nil, state.padMode != nil, state.padMode != .manual {
            state.padMode = nil
        }
    }

    // MARK: - Emoji search

    /// Handles a key while searching emoji. Returns false for actions that should run as usual
    /// (they end the search first).
    private func handleEmojiSearch(_ action: KeyAction) -> Bool {
        var query = state.emojiQuery ?? ""
        switch action {
        case .insert(let text):
            query += text
            if state.shift == .on { state.shift = .off }
        case .digitVariant(let system, let index):
            query += system.digits[index]
        case .space:
            if !query.isEmpty && !query.hasSuffix(" ") { query += " " }
        case .backspace:
            if !query.isEmpty { query.removeLast() }
        case .returnKey, .endEmojiSearch:
            state.emojiQuery = nil
            state.panel = .emoji           // back to the emoji panel, like SwiftKey's ‹
            updateHeight()
            return true
        case .insertEmoji(let e):
            insertEmoji(e)
            return true
        case .shift, .toggleSymbols, .switchLanguage, .nextKeyboard:
            return false                   // keep searching, just change the keys
        default:
            state.emojiQuery = nil         // anything else ends the search
            updateHeight()
            return false
        }
        state.emojiQuery = query
        state.emojiResults = query.trimmingCharacters(in: .whitespaces).isEmpty
            ? []
            : EmojiSearch.shared.search(query, language: state.language.code.lowercased()).map(EmojiTones.display)
        return true
    }

    // MARK: - Feedback

    /// Sound and vibration on key touch-down. iOS only lets keyboards do either with Full Access.
    private func keyFeedback(_ kind: KeySpec.Kind) {
        guard hasFullAccess else { return }
        if state.settings.keySound {
            // The iPhone's own click by default, or a sound from the Sound Pack. Delete, Return and
            // the modifier keys sound slightly different from letters.
            let soundKind: KeySounds.Kind
            switch kind {
            case .backspace: soundKind = .delete
            case .returnKey: soundKind = .returnKey
            case .shift, .symbols, .symbolPage, .emoji, .globe, .space, .padToggle, .padClose: soundKind = .modifier
            default: soundKind = .letter
            }
            KeySounds.play(KeySounds.current(state.settings), kind: soundKind)
        }
        if state.settings.keyVibration {
            haptic.impactOccurred()
            haptic.prepare()
        }
    }

    // MARK: - Open the Arqam app

    /// Set when the app this keyboard is typing into goes to the background (e.g. Arqam opened).
    private var hostLeaving = false

    /// iOS sometimes ignores the first request to open the app. If we're still on screen shortly
    /// after, try once more; if that fails too, show the keyboard's own settings panel, so a single
    /// tap on Settings always does something.
    private func openAppChecked(attempt: Int = 1) {
        hostLeaving = false
        guard openContainingApp() else { state.panel = .settings; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, !self.hostLeaving, self.view.window != nil else { return }
            if attempt < 2 { self.openAppChecked(attempt: attempt + 1) } else { self.state.panel = .settings }
        }
    }

    /// Keyboards have no official API to open their app; this walks the responder chain to the
    /// application object and asks it to open the app's own URL (arqam://settings).
    private func openContainingApp() -> Bool {
        guard let url = URL(string: "arqam://settings") else { return false }
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let r = responder {
            if let app = r as? UIApplication, app.responds(to: selector) {
                typealias OpenURL = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                let open = unsafeBitCast(app.method(for: selector), to: OpenURL.self)
                open(app, selector, url as NSURL, NSDictionary(), nil)
                return true
            }
            responder = r.next
        }
        return false
    }

    static func isEmoji(_ s: String) -> Bool { EmojiText.isEmoji(s) }

    /// Inserts an emoji and learns which word it followed ("morning ☀️"), to offer it there next time.
    private func insertEmoji(_ e: String) {
        learnEmoji(e)
        textDocumentProxy.insertText(e)
        state.noteEmoji(e)
    }

    private func learnEmoji(_ e: String) {
        guard state.settings.learnWords, canLearn else { return }
        let (partial, previous) = WordContext.split(textDocumentProxy.documentContextBeforeInput ?? "")
        guard let word = partial.isEmpty ? previous : partial else { return }
        let lang = state.language
        predictorQueue.async { [predictor] in predictor.learnEmoji(e, after: word, language: lang) }
    }

    // MARK: - Clipboard

    /// Notices that something new was copied, WITHOUT reading it: reading the clipboard is what
    /// makes iOS ask "Allow Paste?". The bar then shows iOS's own Paste button, which hands the
    /// text over with no question, and it's added to the clipboard list at that moment.
    private var fullAccessNoted = false
    private func captureClipboard() {
        let full = hasFullAccess
        if state.hasFullAccess != full { state.hasFullAccess = full }
        if full, !fullAccessNoted {
            fullAccessNoted = true
            DispatchQueue.global(qos: .utility).async { FullAccessStatus.confirm() }
        }
        guard state.settings.clipboardOn, full, !clipboardCheckRunning else { return }
        // The clipboard lives in another system service: ask it off the main thread so a slow
        // answer never delays the keys.
        clipboardCheckRunning = true
        let key = pasteboardCountKey
        Self.clipboardQueue.async { [weak self] in
            let pb = UIPasteboard.general
            let defaults = UserDefaults.standard
            let count = pb.changeCount
            var newText = false
            if count != defaults.integer(forKey: key) {
                defaults.set(count, forKey: key)
                newText = pb.hasStrings          // asks only "is there text?", which iOS allows silently
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.clipboardCheckRunning = false
                if newText { self.state.clipWaiting = true }
            }
        }
    }
    private var clipboardCheckRunning = false
    private static let clipboardQueue = DispatchQueue(label: "arqam.clipboard", qos: .userInitiated)

    private func autoCapitalize(_ before: String) {
        guard state.language.isCased, state.shift != .locked else { return }
        if textDocumentProxy.autocapitalizationType == UITextAutocapitalizationType.none { return }
        let trimmed = before.trimmingCharacters(in: .whitespaces)
        let startOfSentence = trimmed.isEmpty
            || (before.hasSuffix(" ") && [".", "!", "?"].contains(String(trimmed.suffix(1))))
            || before.hasSuffix("\n")
        let wanted: ShiftState = startOfSentence ? .on : .off
        if state.shift != wanted { state.shift = wanted }   // only redraw when it actually changes
    }

    // MARK: - Sizing

    /// Tells iOS which language is being typed, so the app's text box lines up and puts the
    /// cursor on the right for Arabic, Persian and Urdu, and on the left for the others, the way
    /// it does with the iPhone's own keyboards. (Called with every language change, via updateHeight.)
    private func applyPrimaryLanguage() {
        let lang = state.language
        let code = (lang.checkerCode ?? lang.code.lowercased()).replacingOccurrences(of: "_", with: "-")
        if primaryLanguage != code { primaryLanguage = code }
    }

    private func updateHeight() {
        applyPrimaryLanguage()
        let screen = view.window?.windowScene?.screen.bounds ?? UIScreen.main.bounds
        let long = max(screen.width, screen.height)
        if long > 0, state.screenHeight != long { state.screenHeight = long }
        let m = state.metrics(isPad: traitCollection.userInterfaceIdiom == .pad,
                              compactHeight: traitCollection.verticalSizeClass == .compact)
        // Panels (emoji, settings, clipboard) keep the keyboard's height so the app doesn't jump.
        let h = KeyboardLayout.height(for: state, m: m)
        guard heightConstraint?.constant != h else { return }
        heightConstraint?.constant = h
        view.setNeedsLayout()
    }
}
