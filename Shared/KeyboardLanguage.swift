import Foundation

/// Keyboard languages. Layout data (rows, long-press letters, punctuation, symbols)
/// lives in languages.json, shared with the HTML preview so both stay identical.
/// To add a language: add an entry to languages.json and a case here with the same id.
enum KeyboardLanguage: String, CaseIterable, Identifiable, Codable {
    case english, arabic, persian, urdu, hindi
    case french, spanish, portuguese, german, italian, turkish, russian, greek

    var id: String { rawValue }

    private var data: LanguageData { LanguageData.table[rawValue] ?? LanguageData.fallback }

    var displayName: String { data.name }
    /// Short code shown on the space bar ("AR EN").
    var code: String { data.code }
    var shortLabel: String { code }
    /// Default digits when "Match digits to language" is on.
    var nativeNumerals: NumeralSystem { NumeralSystem(rawValue: data.native) ?? .western }
    var hasShift: Bool { data.shift }
    /// Has upper/lower case (so auto-capitalisation applies). Hindi's shift layer is not case.
    var isCased: Bool { data.shift && data.shiftRows == nil }
    var hasDiacritics: Bool { data.diacritics }
    var lettersLabel: String { data.letters }
    /// UITextChecker language code for completions, if iOS has a dictionary for it.
    var checkerCode: String? { data.checker }
    var punctuation: [String] { data.punct }
    var isRightToLeft: Bool { ["arabic", "persian", "urdu"].contains(rawValue) }

    /// Three letter rows. The number row is added separately.
    var rows: [[String]] { data.rows }

    /// Rows while shift is on: an explicit table (Hindi) or the upper-cased letters.
    var shiftedRows: [[String]] {
        if let rows = data.shiftRows { return rows }
        return data.rows.map { $0.map(uppercased) }
    }

    func uppercased(_ s: String) -> String {
        if let id = data.upperLocale { return s.uppercased(with: Locale(identifier: id)) }   // Turkish i → İ
        return s.uppercased()
    }

    /// Long-press choices for a letter. The letter itself is always first.
    func alternates(for key: String) -> [String] {
        let lower = key.lowercased()
        guard let alts = data.alts[key] ?? data.alts[lower] else { return [] }
        let isUpper = key != lower && data.shiftRows == nil
        return [key] + alts.map { isUpper ? uppercased($0) : $0 }
    }

    /// Symbols window when the number row is off: three rows like the iPhone's own 123 page, the
    /// digits first, then the most used symbols; everything else is on page 2. The keyboard keeps
    /// the same height as the letters.
    func compactSymbolRows(page: Int, digits: [String]) -> [[String]] {
        let arabicScript = isRightToLeft
        if page == 2 {
            return [["[", "]", "{", "}", "#", "%", "^", "*", "+", "="],
                    ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"],
                    arabicScript ? ["«", "»", "…", "ـ", "٫", "٬", "﷼", "°"]
                                 : ["«", "»", "…", "°", "§", "©", "®", "™"]]
        }
        return [digits,
                ["-", "/", ":", arabicScript ? "؛" : ";", "(", ")", "$", "&", "@", "\""],
                arabicScript ? [".", "،", "؟", "!", "'", "#", "٪", "*"]
                             : [".", ",", "?", "!", "'", "#", "%", "*"]]
    }

    /// Symbols window when the number row is on (digits already on top): the same order as the
    /// three-row page and the iPhone's own 123 / #+= pages, with the extra row used for more symbols.
    /// Page 1: iPhone 123 row 2, iPhone #+= row 1, then the iPhone's . , ? ! ' and three more.
    /// Page 2: the rest of iPhone #+= and the extra symbols (currencies, ©, ±…).
    func symbolRows(page: Int) -> [[String]] {
        let arabicScript = isRightToLeft
        if page == 2 {
            return [["\\", "|", "<", ">", "€", "£", "¥", "•", "`", "‰"],
                    arabicScript ? ["«", "»", "°", "ـ", "٫", "٬", "﷼", "§", "©", "™"]
                                 : ["«", "»", "°", "§", "©", "®", "™", "¢", "₹", "¶"],
                    [".", arabicScript ? "،" : ",", arabicScript ? "؟" : "?", "!", "'", "÷", "×", "±"]]
        }
        return [["-", "/", ":", arabicScript ? "؛" : ";", "(", ")", "$", "&", "@", "\""],
                ["[", "]", "{", "}", "#", arabicScript ? "٪" : "%", "^", "*", "+", "="],
                [".", arabicScript ? "،" : ",", arabicScript ? "؟" : "?", "!", "'", "…", "_", "~"]]
    }

    /// Arabic-script tashkeel, in the order shown by the diacritics key.
    static let arabicDiacritics: [String] = [
        "\u{064E}", "\u{064B}", "\u{064F}", "\u{064C}", "\u{0650}",
        "\u{064D}", "\u{0652}", "\u{0651}", "\u{0670}", "\u{0640}"
    ]
}

/// One entry of languages.json.
struct LanguageData: Decodable {
    let id: String
    let name: String
    let code: String
    let native: String
    let shift: Bool
    let diacritics: Bool
    let letters: String
    let checker: String?
    let upperLocale: String?
    let rows: [[String]]
    let shiftRows: [[String]]?
    let alts: [String: [String]]
    let punct: [String]
    let symbols: [[String]]

    static let table: [String: LanguageData] = {
        guard let url = Bundle.main.url(forResource: "languages", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([LanguageData].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    }()

    static let fallback = LanguageData(
        id: "english", name: "English", code: "EN", native: "western", shift: true, diacritics: false,
        letters: "ABC", checker: "en_US", upperLocale: nil,
        rows: [Array("qwertyuiop").map(String.init), Array("asdfghjkl").map(String.init), Array("zxcvbnm").map(String.init)],
        shiftRows: nil, alts: [:], punct: [".", ",", "?", "!"],
        symbols: [["@", "#", "$", "%", "&", "*", "-", "+", "(", ")"],
                  ["!", "\"", "'", ":", ";", "/", "?", ",", ".", "_"],
                  ["~", "`", "…", "¿", "¡", "«", "»", "‰"]])
}
