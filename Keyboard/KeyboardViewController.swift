import UIKit
import SwiftUI

/// Principal class of the keyboard extension (see Keyboard-Info.plist).
final class KeyboardViewController: UIInputViewController {

    private let state = KeyboardState()
    private lazy var engine = TouchEngine(state: state) { [weak self] action in self?.handle(action) }
    private var host: UIHostingController<KeyboardView>?
    private var heightConstraint: NSLayoutConstraint?
    private let predictor = WordPredictor()
    /// All predictor work runs here, off the main thread, so typing never waits for it.
    private let predictorQueue = DispatchQueue(label: "arqam.predictor", qos: .userInitiated)
    private var suggestionRequest = 0
    private var lastKeyboardType: UIKeyboardType?
    private let pasteboardCountKey = "lastPasteboardChangeCount"

    override func viewDidLoad() {
        super.viewDidLoad()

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

        let height = view.heightAnchor.constraint(equalToConstant: 260)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heightConstraint = height
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        state.reload()               // pick up changes made in the container app
        state.panel = .keys
        state.hasFullAccess = hasFullAccess
        if hasFullAccess { FullAccessStatus.confirm() }
        let clearedAt = state.settings.historyClearedAt
        predictorQueue.async { [predictor] in predictor.applyClear(since: clearedAt) }
        state.padDismissed = false
        updateNumberPad()
        state.reloadClips()
        captureClipboard()
        updateHeight()
        autoCapitalizeIfNeeded()
        refreshSuggestions()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        captureClipboard()   // pick up anything copied while the keyboard was hidden
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        engine.cancelAll()
        predictorQueue.async { [predictor] in predictor.save() }
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        // Keyboards get very little memory: drop everything that can be rebuilt.
        EmojiGroup.purge()
        state.purgeCaches()
        predictorQueue.async { [predictor] in predictor.purgeCaches(); predictor.save() }
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        if state.needsGlobeKey != needsInputModeSwitchKey {
            state.needsGlobeKey = needsInputModeSwitchKey
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateHeight()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        updateNumberPad()
        autoCapitalizeIfNeeded()
        refreshSuggestions()
        captureClipboard()
    }

    // MARK: - Actions

    private func handle(_ action: KeyAction) {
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
            textDocumentProxy.insertText(text)
            if state.shift == .on { state.shift = .off }

        case .digitVariant(let system, let index):
            textDocumentProxy.insertText(system.digits[index])
            if state.settings.longPressSwitchesRow && system != state.rowSystem {
                state.setRowSystem(system)
            }

        case .backspace:
            textDocumentProxy.deleteBackward()
            autoCapitalizeIfNeeded()

        case .space:
            learnCurrentWord()
            textDocumentProxy.insertText(" ")
            autoCapitalizeIfNeeded()

        case .returnKey:
            learnCurrentWord()
            textDocumentProxy.insertText("\n")
            autoCapitalizeIfNeeded()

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
            autoCapitalizeIfNeeded()

        case .nextKeyboard:
            advanceToNextInputMode()

        case .showPanel(let panel):
            engine.cancelAll()
            if panel == .clipboard { captureClipboard() }
            if panel == .convert { state.convertSource = currentConvertSource() }
            state.panel = panel

        case .openNumberPad:
            engine.cancelAll()
            state.panel = .keys
            state.padWestern = state.settings.padDigits == .western
            state.padMode = .manual
            updateHeight()

        case .convert(let target):
            guard let source = state.convertSource else { break }
            let converted = NumberConverter.convert(source.text, to: target)
            if !source.fromSelection {
                for _ in 0..<source.text.count { textDocumentProxy.deleteBackward() }
            }
            textDocumentProxy.insertText(converted)       // replaces the selection when there is one
            state.convertSource = nil
            state.panel = .keys

        case .toggleNumberRow:
            state.toggleNumberRow()
            updateHeight()
        }
        refreshSuggestions()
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

    private func refreshSuggestions() {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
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
        suggestionRequest += 1
        let request = suggestionRequest
        predictorQueue.async { [weak self, predictor] in
            let list = predictor.suggestions(prefix: partial, previous: previous, language: lang)
            DispatchQueue.main.async {
                guard let self, request == self.suggestionRequest else { return }   // a newer keystroke won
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

    // MARK: - Convert numbers

    private func currentConvertSource() -> ConvertSource? {
        if let selected = textDocumentProxy.selectedText, NumberConverter.containsDigits(selected) {
            return ConvertSource(text: selected, fromSelection: true)
        }
        if let number = NumberConverter.trailingNumber(in: textDocumentProxy.documentContextBeforeInput ?? "") {
            return ConvertSource(text: number, fromSelection: false)
        }
        return nil
    }

    // MARK: - Clipboard

    /// Adds newly copied text to the clipboard list. Reading the pasteboard needs Full Access.
    private func captureClipboard() {
        if state.hasFullAccess != hasFullAccess { state.hasFullAccess = hasFullAccess }
        if hasFullAccess { FullAccessStatus.confirm() }
        guard state.settings.clipboardOn, hasFullAccess else { return }
        let pb = UIPasteboard.general
        let defaults = UserDefaults.standard
        guard pb.changeCount != defaults.integer(forKey: pasteboardCountKey) else { return }
        defaults.set(pb.changeCount, forKey: pasteboardCountKey)
        guard pb.hasStrings, let text = pb.string, !text.isEmpty else { return }
        state.addClip(text)
    }

    private func autoCapitalizeIfNeeded() {
        guard state.language.isCased, state.shift != .locked else { return }
        if textDocumentProxy.autocapitalizationType == UITextAutocapitalizationType.none { return }
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let trimmed = before.trimmingCharacters(in: .whitespaces)
        let startOfSentence = trimmed.isEmpty
            || (before.hasSuffix(" ") && [".", "!", "?"].contains(String(trimmed.suffix(1))))
            || before.hasSuffix("\n")
        state.shift = startOfSentence ? .on : .off
    }

    // MARK: - Sizing

    private func updateHeight() {
        let m = KeyboardMetrics(isPad: traitCollection.userInterfaceIdiom == .pad,
                                compactHeight: traitCollection.verticalSizeClass == .compact)
        // Panels (emoji, settings, clipboard) keep the keyboard's height so the app doesn't jump.
        heightConstraint?.constant = KeyboardLayout.height(for: state, m: m)
    }
}
