import Foundation
import CoreGraphics

/// Everything the user can configure. Shared by the app and the keyboard.
struct KeyboardSettings: Codable, Equatable {
    /// Number types the user turned on, in their order.
    /// First = default on the number row; the rest show on long-press, in this order.
    var numeralOrder: [NumeralSystem] = [.western, .arabicIndic]

    /// When on, each language uses its own default digits (see `languageNumerals`).
    var matchLanguage: Bool = false

    /// Per-language default when `matchLanguage` is on. Key = KeyboardLanguage.rawValue.
    /// A language without an entry uses its native digits (if enabled) or the first enabled type.
    var languageNumerals: [String: NumeralSystem] = [:]

    /// A type chosen from inside the keyboard (cycle key / long-press) while
    /// `matchLanguage` is off. Cleared whenever the app saves new settings.
    var keyboardPick: NumeralSystem? = nil

    /// Languages the user turned on, in swipe order.
    var enabledLanguages: [KeyboardLanguage] = [.english, .arabic]
    var currentLanguage: KeyboardLanguage = .english
    var showNumberRow: Bool = true

    // Word suggestions
    var suggestionsOn: Bool = true
    var learnWords: Bool = true
    /// Set by "Clear typing history" in the app; the keyboard wipes anything learned before it.
    var historyClearedAt: Date = .distantPast

    // Clipboard
    var clipboardOn: Bool = true
    var clipRetention: ClipRetention = .day

    /// Icons in the top bar (shown at the start of an empty line), in order.
    var toolbarItems: [ToolbarItem] = ToolbarItem.defaults

    // Look and feel
    /// Fit the keys to the screen size. When off, `keyboardSize` is used.
    var autoKeyboardHeight: Bool = true
    var keyboardSize: KeyboardSize = .normal
    var theme: KeyboardTheme = .system
    var keyPressEffect: KeyPressEffect = .popUp
    /// Click sound on each key (needs Full Access).
    var keySound: Bool = false
    /// Light vibration on each key (needs Full Access).
    var keyVibration: Bool = false
    /// How many rows of emoji the emoji panel shows (3 to 7; more rows = smaller emoji).
    var emojiRows: Int = 4

    // Paid looks (see Premium.swift)
    /// A paid theme ("p:<id>") or a custom one ("c:<id>"); nil = the free `theme`.
    var styleTheme: String? = nil
    var customThemes: [CustomTheme] = []
    /// Packs bought (written by the app from the App Store).
    var ownedPacks: [String] = []
    /// Arqam Plus: every pack, the theme maker, all sounds and fonts.
    var plus: Bool = false
    /// Key sound ("default" = the iPhone's own click).
    var keySoundID: String = "default"
    /// Key font ("system" = Apple's font).
    var keyFontID: String = "system"

    // Number pad
    /// Show the number pad by itself in number-only fields (phone, amount, PIN).
    var autoNumberPad: Bool = true
    var padDigits: PadDigits = .numberRow

    var updatedAt: Date = .distantPast

    /// Version of this saved format. Bump it when a new build has to change saved values
    /// (see `migrated()`); just adding a new setting with a default does NOT need a bump.
    var schemaVersion: Int = KeyboardSettings.currentSchema
    static let currentSchema = 4

    /// The number type shown on the row for a language.
    func rowSystem(for language: KeyboardLanguage) -> NumeralSystem {
        let order = numeralOrder.isEmpty ? [.western] : numeralOrder
        if matchLanguage {
            if let mapped = languageNumerals[language.rawValue], order.contains(mapped) { return mapped }
            if order.contains(language.nativeNumerals) { return language.nativeNumerals }
            return order[0]
        }
        if let pick = keyboardPick, order.contains(pick) { return pick }
        return order[0]
    }

    /// Choices in the long-press popup: the row's type first, then the others in the user's order.
    func variantSystems(for language: KeyboardLanguage) -> [NumeralSystem] {
        let primary = rowSystem(for: language)
        return [primary] + numeralOrder.filter { $0 != primary }
    }

    /// Makes `system` the row's type for `language` (from the keyboard).
    mutating func setRowSystem(_ system: NumeralSystem, for language: KeyboardLanguage) {
        if matchLanguage {
            languageNumerals[language.rawValue] = system
        } else {
            keyboardPick = system
        }
    }

    /// Keeps the settings internally consistent.
    func normalized() -> KeyboardSettings {
        var s = self
        var seen = Set<NumeralSystem>()
        s.numeralOrder = s.numeralOrder.filter { seen.insert($0).inserted }
        if s.numeralOrder.isEmpty { s.numeralOrder = [.western] }
        if s.enabledLanguages.isEmpty { s.enabledLanguages = [.english] }
        if !s.enabledLanguages.contains(s.currentLanguage) {
            s.currentLanguage = s.enabledLanguages[0]
        }
        s.emojiRows = min(max(s.emojiRows, 3), 7)
        return s
    }
}

/// Icons the user can put in the keyboard's top bar.
enum ToolbarItem: String, Codable, CaseIterable, Identifiable {
    case settings, clipboard, emoji, numberPad, numberType, language, hideKeyboard
    var id: String { rawValue }

    /// What a new user gets.
    static let defaults: [ToolbarItem] = [.settings, .numberType, .clipboard, .hideKeyboard]

    var title: String {
        switch self {
        case .clipboard:  return loc("Clipboard")
        case .emoji:      return loc("Emoji")
        case .numberPad:  return loc("Number pad")
        case .numberType: return loc("Number type")
        case .language:   return loc("Language")
        case .settings:   return loc("Quick options")
        case .hideKeyboard: return loc("Hide keyboard")
        }
    }

    /// SF Symbol shown on the bar.
    var icon: String {
        switch self {
        case .clipboard:  return "doc.on.clipboard"
        case .emoji:      return "face.smiling"
        case .numberPad:  return "circle.grid.3x3"
        case .numberType: return "textformat.123"
        case .language:   return "globe"
        case .settings:   return "slider.horizontal.3"   // not a gear: the 🙂 key's gear opens the app's Settings
        case .hideKeyboard: return "keyboard.chevron.compact.down"
        }
    }
}

/// Which digits the number pad types.
enum PadDigits: String, Codable, CaseIterable, Identifiable {
    case numberRow   // same type as the number row
    case western     // always 0–9 (some apps only accept these in phone fields)
    var id: String { rawValue }
    var title: String { self == .numberRow ? loc("Same as number row") : loc("Western Arabic 0–9") }
}

/// Keyboard colours.
enum KeyboardTheme: String, Codable, CaseIterable, Identifiable {
    // Shown in this order. (Saved by name, so the order can change freely.)
    case system, light, dark, glass, graphite, midnight, ocean, forest, gold, sand, mint, rose
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system:   return loc("Automatic")
        case .light:    return loc("Light")
        case .dark:     return loc("Dark")
        case .glass:    return loc("Glass")
        case .graphite: return loc("Graphite")
        case .midnight: return loc("Midnight")
        case .ocean:    return loc("Ocean")
        case .forest:   return loc("Forest")
        case .gold:     return loc("Muscat Gold")
        case .sand:     return loc("Sand")
        case .mint:     return loc("Mint")
        case .rose:     return loc("Rose")
        }
    }
}

/// Keyboard height chosen by hand (when Automatic is off).
enum KeyboardSize: String, Codable, CaseIterable, Identifiable {
    case smaller, normal, larger
    var id: String { rawValue }
    var title: String {
        switch self {
        case .smaller: return loc("Smaller")
        case .normal:  return loc("Normal")
        case .larger:  return loc("Larger")
        }
    }
    /// Multiplies the reference key size (47 pt on iPhone portrait: 42 / 47 / 52).
    var scale: CGFloat {
        switch self {
        case .smaller: return 0.89
        case .normal:  return 1
        case .larger:  return 1.11
        }
    }
}

/// What a key does visually when pressed.
enum KeyPressEffect: String, Codable, CaseIterable, Identifiable {
    case popUp      // the letter pops up above the finger, like iOS
    case highlight  // the key only darkens
    case none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .popUp:     return loc("Pop-up")
        case .highlight: return loc("Highlight")
        case .none:      return loc("None")
        }
    }
}

/// How long copied (not saved) clips stay in the clipboard list.
enum ClipRetention: String, Codable, CaseIterable, Identifiable {
    case hour, day, week, forever
    var id: String { rawValue }
    var title: String {
        switch self {
        case .hour: return loc("1 hour")
        case .day: return loc("1 day")
        case .week: return loc("1 week")
        case .forever: return loc("Until deleted")
        }
    }
    var seconds: TimeInterval? {
        switch self {
        case .hour: return 3600
        case .day: return 86_400
        case .week: return 604_800
        case .forever: return nil
        }
    }
}

/// Tolerant decoding, so adding features never breaks saved data:
/// * a field missing from older saved data takes its default;
/// * a field this build doesn't know (saved by a newer build) is ignored;
/// * an unknown value inside a list (e.g. a removed toolbar icon) is skipped, not the whole list;
/// * a value that can't be read falls back to its default instead of resetting everything.
extension KeyboardSettings {
    enum CodingKeys: String, CodingKey {
        case numeralOrder, matchLanguage, languageNumerals, keyboardPick
        case enabledLanguages, currentLanguage, showNumberRow
        case suggestionsOn, learnWords, historyClearedAt
        case clipboardOn, clipRetention, autoNumberPad, padDigits, toolbarItems
        case autoKeyboardHeight, keyboardSize, theme, keyPressEffect, keySound, keyVibration
        case styleTheme, customThemes, ownedPacks, plus, keySoundID, keyFontID, emojiRows
        case updatedAt, schemaVersion
    }

    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            ((try? c.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
        }
        /// A list of enum values, skipping any this build doesn't know.
        func list<E: RawRepresentable>(_ key: CodingKeys, _ fallback: [E]) -> [E] where E.RawValue == String {
            guard let raw = (try? c.decodeIfPresent([String].self, forKey: key)) ?? nil else { return fallback }
            return raw.compactMap(E.init(rawValue:))
        }
        numeralOrder = list(.numeralOrder, numeralOrder)
        matchLanguage = value(.matchLanguage, matchLanguage)
        let mapped: [String: String] = value(.languageNumerals, [:])
        languageNumerals = mapped.compactMapValues(NumeralSystem.init(rawValue:))
        keyboardPick = value(.keyboardPick, keyboardPick)
        enabledLanguages = list(.enabledLanguages, enabledLanguages)
        currentLanguage = value(.currentLanguage, currentLanguage)
        showNumberRow = value(.showNumberRow, showNumberRow)
        suggestionsOn = value(.suggestionsOn, suggestionsOn)
        learnWords = value(.learnWords, learnWords)
        historyClearedAt = value(.historyClearedAt, historyClearedAt)
        clipboardOn = value(.clipboardOn, clipboardOn)
        clipRetention = value(.clipRetention, clipRetention)
        // Number pad options are no longer shown in the app, so they always use their defaults
        // (pad on in number fields, in the number row's digits; ⇄ on the pad switches to 0–9).
        toolbarItems = list(.toolbarItems, toolbarItems)
        autoKeyboardHeight = value(.autoKeyboardHeight, autoKeyboardHeight)
        keyboardSize = value(.keyboardSize, keyboardSize)
        theme = value(.theme, theme)
        keyPressEffect = value(.keyPressEffect, keyPressEffect)
        keySound = value(.keySound, keySound)
        keyVibration = value(.keyVibration, keyVibration)
        styleTheme = value(.styleTheme, styleTheme)
        customThemes = value(.customThemes, customThemes)
        ownedPacks = value(.ownedPacks, ownedPacks)
        plus = value(.plus, plus)
        keySoundID = value(.keySoundID, keySoundID)
        keyFontID = value(.keyFontID, keyFontID)
        emojiRows = value(.emojiRows, emojiRows)
        updatedAt = value(.updatedAt, updatedAt)
        schemaVersion = value(.schemaVersion, 1)     // data saved before versioning = version 1
    }

    /// Upgrades settings saved by an older build. Each step runs once, in order, and only
    /// changes what it has to, so the user's own choices are kept.
    func migrated() -> KeyboardSettings {
        var s = self
        if s.schemaVersion < 2 {
            // v2: the top bar starts with Settings + Clipboard (Convert was removed). Only reset
            // it if the user never changed the old default list.
            let oldDefault: [ToolbarItem] = [.clipboard, .emoji, .numberPad, .numberType, .language, .settings]
            if s.toolbarItems == oldDefault { s.toolbarItems = ToolbarItem.defaults }
        }
        if s.schemaVersion < 3 {
            // v3: Number type joins the default top bar. Only if the user kept the v2 default.
            if s.toolbarItems == [.settings, .clipboard] { s.toolbarItems = ToolbarItem.defaults }
        }
        if s.schemaVersion < 4 {
            // v4: a "hide keyboard" button joins the top bar (the user can remove it).
            if !s.toolbarItems.contains(.hideKeyboard) { s.toolbarItems.append(.hideKeyboard) }
        }
        // Future steps go here: if s.schemaVersion < 5 { … }
        s.schemaVersion = KeyboardSettings.currentSchema
        return s
    }
}

/// Saves settings to the App Group (shared with the containing app) and to the
/// extension's own defaults.
///
/// Why two places: Apple only guarantees a keyboard can use the shared App Group
/// container when the user has turned on "Allow Full Access". Without it, changes
/// made inside the keyboard still persist locally. On load, the newest copy wins.
enum SettingsStore {
    /// Must match the App Group in both .entitlements files and in the developer portal.
    static let appGroupID = "group.com.elyas.arqam"
    private static let key = "keyboardSettings.v2"

    private static var group: UserDefaults? { UserDefaults(suiteName: appGroupID) }

    static func load() -> KeyboardSettings {
        let decoder = JSONDecoder()
        let candidates: [KeyboardSettings] = [group, UserDefaults.standard]
            .compactMap { $0?.data(forKey: key) }
            .compactMap { try? decoder.decode(KeyboardSettings.self, from: $0) }
        let newest = candidates.max(by: { $0.updatedAt < $1.updatedAt }) ?? KeyboardSettings()
        return newest.migrated().normalized()
    }

    @discardableResult
    static func save(_ settings: KeyboardSettings) -> KeyboardSettings {
        var s = settings.normalized()
        s.updatedAt = Date()
        if let data = try? JSONEncoder().encode(s) {
            group?.set(data, forKey: key)
            UserDefaults.standard.set(data, forKey: key)
        }
        SettingsSignal.post()
        return s
    }
}

/// Tells the keyboard, wherever it is open, that the settings changed (a Darwin notification:
/// no data is sent, the keyboard just re-reads its settings).
enum SettingsSignal {
    private static let name = "com.elyas.arqam.settings-changed" as CFString
    private static var handler: (() -> Void)?

    static func post() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(name), nil, nil, true)
    }

    /// Calls `onChange` on the main thread after any save (in the app or the keyboard).
    static func observe(_ onChange: @escaping () -> Void) {
        let first = handler == nil
        handler = onChange
        guard first else { return }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
            DispatchQueue.main.async { SettingsSignal.handler?() }
        }, name, nil, .deliverImmediately)
    }
}
