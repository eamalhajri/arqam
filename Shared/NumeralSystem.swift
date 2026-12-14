import Foundation

/// A set of ten digits for the keyboard's number row.
///
/// The user turns on the types they want in the app and puts them in order:
/// the first is the default on the number row, the rest appear when a digit
/// key is long-pressed. With "Match digits to language" on, each keyboard
/// language gets its own default instead (English → Western, Arabic → Arabic-Indic…).
enum NumeralSystem: String, CaseIterable, Identifiable, Codable {
    case western, arabicIndic, persian
    case devanagari, bengali, gurmukhi, gujarati, tamil, telugu, kannada, malayalam
    case greekAlphabetic
    case roman

    var id: String { rawValue }

    /// Has a zero and place value, so numbers can be converted to/from it.
    var isPositional: Bool { self != .greekAlphabetic && self != .roman }

    /// Localized name (see Localizable.xcstrings).
    var displayName: String { loc(englishName) }

    /// Where these digits are used (shown under each type in the app).
    var usage: String {
        switch self {
        case .western:         return "English and most languages worldwide"
        case .arabicIndic:     return "Arabic in the Gulf, Egypt and the Levant"
        case .persian:         return "Persian and Urdu; 4, 5 and 6 look different from Arabic"
        case .devanagari:      return "Hindi, Marathi and Nepali"
        case .bengali:         return "Bengali and Assamese"
        case .gurmukhi:        return "Punjabi"
        case .gujarati:        return "Gujarati"
        case .tamil:           return "Tamil"
        case .telugu:          return "Telugu"
        case .kannada:         return "Kannada"
        case .malayalam:       return "Malayalam"
        case .greekAlphabetic: return "Traditional Greek numbering with letters (α = 1, β = 2…)"
        case .roman:           return "Roman numerals, for lists, chapters and clocks"
        }
    }

    var englishName: String {
        switch self {
        case .western:         return "Western Arabic"
        case .arabicIndic:     return "Eastern Arabic"
        case .persian:         return "Persian / Urdu"
        case .devanagari:      return "Devanagari (Hindi, Marathi)"
        case .bengali:         return "Bengali"
        case .gurmukhi:        return "Gurmukhi (Punjabi)"
        case .gujarati:        return "Gujarati"
        case .tamil:           return "Tamil"
        case .telugu:          return "Telugu"
        case .kannada:         return "Kannada"
        case .malayalam:       return "Malayalam"
        case .greekAlphabetic: return "Greek alphabetic"
        case .roman:           return "Roman (I–X)"
        }
    }

    /// Tiny tag shown under each choice in the long-press popup.
    var shortCode: String {
        switch self {
        case .western: return "0-9"
        case .arabicIndic: return "AR"
        case .persian: return "FA"
        case .devanagari: return "HI"
        case .bengali: return "BN"
        case .gurmukhi: return "PA"
        case .gujarati: return "GU"
        case .tamil: return "TA"
        case .telugu: return "TE"
        case .kannada: return "KN"
        case .malayalam: return "ML"
        case .greekAlphabetic: return "EL"
        case .roman: return "I-X"
        }
    }

    /// The ten number-row keys, in keyboard order (1…9 then 0).
    var digits: [String] {
        switch self {
        case .greekAlphabetic:
            return ["α", "β", "γ", "δ", "ε", "ϛ", "ζ", "η", "θ", "ι"].map { $0 + "ʹ" }
        case .roman:   // no zero in Roman numerals: the tenth key is X (10)
            return ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
        default:
            let order: [UInt32] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 0]
            return order.compactMap { Unicode.Scalar(zeroScalar + $0) }.map { String(Character($0)) }
        }
    }

    /// "1 2 3 … 0" for previews. The left-to-right marks stop Arabic-Indic digits
    /// separated by spaces from being displayed in reverse order.
    var sample: String { "\u{200E}" + digits.joined(separator: "\u{200E} ") }

    /// Label for the in-keyboard cycle key.
    var keyLabel: String {
        switch self {
        case .greekAlphabetic: return "αβγ"
        case .roman: return "IVX"
        default: return digits.prefix(3).joined()
        }
    }

    private var zeroScalar: UInt32 {
        switch self {
        case .western:     return 0x0030
        case .arabicIndic: return 0x0660
        case .persian:     return 0x06F0
        case .devanagari:  return 0x0966
        case .bengali:     return 0x09E6
        case .gurmukhi:    return 0x0A66
        case .gujarati:    return 0x0AE6
        case .tamil:       return 0x0BE6
        case .telugu:      return 0x0C66
        case .kannada:     return 0x0CE6
        case .malayalam:   return 0x0D66
        case .greekAlphabetic, .roman: return 0x0030   // not used
        }
    }
}
