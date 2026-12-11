import Foundation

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

    /// When on, picking a different type from the long-press popup also makes it
    /// the number row's type (otherwise it only types that one digit).
    var longPressSwitchesRow: Bool = false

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
    var toolbarItems: [ToolbarItem] = ToolbarItem.allCases

    // Number pad
    /// Show the number pad by itself in number-only fields (phone, amount, PIN).
    var autoNumberPad: Bool = true
    var padDigits: PadDigits = .numberRow

    var updatedAt: Date = .distantPast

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
        return s
    }
}

/// Icons the user can put in the keyboard's top bar.
enum ToolbarItem: String, Codable, CaseIterable, Identifiable {
    case clipboard, emoji, convert, numberPad, numberType, language, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .clipboard:  return loc("Clipboard")
        case .emoji:      return loc("Emoji")
        case .convert:    return loc("Convert numbers")
        case .numberPad:  return loc("Number pad")
        case .numberType: return loc("Number type")
        case .language:   return loc("Language")
        case .settings:   return loc("Settings")
        }
    }

    /// SF Symbol shown on the bar.
    var icon: String {
        switch self {
        case .clipboard:  return "doc.on.clipboard"
        case .emoji:      return "face.smiling"
        case .convert:    return "arrow.left.arrow.right"
        case .numberPad:  return "circle.grid.3x3"
        case .numberType: return "textformat.123"
        case .language:   return "globe"
        case .settings:   return "gearshape"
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

/// Tolerant decoding: settings saved by an older build (with fewer fields) still load,
/// and missing fields take their defaults.
extension KeyboardSettings {
    enum CodingKeys: String, CodingKey {
        case numeralOrder, matchLanguage, languageNumerals, longPressSwitchesRow, keyboardPick
        case enabledLanguages, currentLanguage, showNumberRow
        case suggestionsOn, learnWords, historyClearedAt
        case clipboardOn, clipRetention, autoNumberPad, padDigits, toolbarItems, updatedAt
    }

    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            ((try? c.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
        }
        numeralOrder = value(.numeralOrder, numeralOrder)
        matchLanguage = value(.matchLanguage, matchLanguage)
        languageNumerals = value(.languageNumerals, languageNumerals)
        longPressSwitchesRow = value(.longPressSwitchesRow, longPressSwitchesRow)
        keyboardPick = value(.keyboardPick, keyboardPick)
        enabledLanguages = value(.enabledLanguages, enabledLanguages)
        currentLanguage = value(.currentLanguage, currentLanguage)
        showNumberRow = value(.showNumberRow, showNumberRow)
        suggestionsOn = value(.suggestionsOn, suggestionsOn)
        learnWords = value(.learnWords, learnWords)
        historyClearedAt = value(.historyClearedAt, historyClearedAt)
        clipboardOn = value(.clipboardOn, clipboardOn)
        clipRetention = value(.clipRetention, clipRetention)
        // Number pad options are no longer shown in the app, so they always use their defaults
        // (pad on in number fields, in the number row's digits; ⇄ on the pad switches to 0–9).
        toolbarItems = value(.toolbarItems, toolbarItems)
        updatedAt = value(.updatedAt, updatedAt)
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
        return newest.normalized()
    }

    @discardableResult
    static func save(_ settings: KeyboardSettings) -> KeyboardSettings {
        var s = settings.normalized()
        s.updatedAt = Date()
        if let data = try? JSONEncoder().encode(s) {
            group?.set(data, forKey: key)
            UserDefaults.standard.set(data, forKey: key)
        }
        return s
    }
}
