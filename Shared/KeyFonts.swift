import Foundation
import CoreText
import UIKit

/// Fonts for the letters on the keys (the Font Pack). Open Font Licence fonts, shipped inside
/// the keyboard. A font is only used on keyboards whose letters it fully covers, so the keys
/// never mix two fonts; other languages keep the system font.
enum KeyFonts {
    struct KeyFont: Identifiable, Equatable {
        let id: String
        let name: String
        let file: String
        let detail: String
        let languages: Set<KeyboardLanguage>
        var isFree: Bool { id == "system" }
    }

    private static let latin: Set<KeyboardLanguage> = [.english, .french, .spanish, .portuguese, .german, .italian, .turkish]
    private static let arabicScript: Set<KeyboardLanguage> = [.arabic, .persian, .urdu]

    static let all: [KeyFont] = [
        KeyFont(id: "system", name: "System", file: "", detail: "Apple’s own font", languages: Set(KeyboardLanguage.allCases)),
        KeyFont(id: "cairo", name: "Cairo", file: "Cairo", detail: "Modern and rounded", languages: latin.union(arabicScript)),
        KeyFont(id: "tajawal", name: "Tajawal", file: "Tajawal-Medium", detail: "Clean and light", languages: [.arabic, .english]),
        KeyFont(id: "kufi", name: "Kufi", file: "NotoKufiArabic", detail: "Geometric Kufi", languages: latin.union(arabicScript)),
        KeyFont(id: "reemkufi", name: "Reem Kufi", file: "ReemKufi", detail: "Bold, modern Kufi", languages: latin.union(arabicScript)),
        KeyFont(id: "messiri", name: "El Messiri", file: "ElMessiri", detail: "Elegant and refined",
                languages: latin.union(arabicScript).union([.russian])),
        KeyFont(id: "amiri", name: "Amiri", file: "Amiri-Regular", detail: "Classic Naskh, like books", languages: latin.union(arabicScript)),
        KeyFont(id: "ruqaa", name: "Ruqaa", file: "ArefRuqaa-Regular", detail: "Handwritten Ruqaa",
                languages: arabicScript.union([.english])),
        KeyFont(id: "lalezar", name: "Lalezar", file: "Lalezar-Regular", detail: "Bold display", languages: latin.union(arabicScript)),
        KeyFont(id: "changa", name: "Changa", file: "Changa", detail: "Sporty and strong", languages: latin.union(arabicScript)),
    ]

    private static let lock = NSLock()
    /// PostScript names of registered fonts ("" = could not be loaded; never retried).
    private static var names: [String: String] = [:]

    /// Registers the font once and returns its PostScript name. Slow the first time: call it off
    /// the main thread (the keyboard does), never while drawing.
    @discardableResult
    static func register(_ font: KeyFont) -> String? {
        if font.isFree { return nil }
        lock.lock()
        if let n = names[font.id] { lock.unlock(); return n.isEmpty ? nil : n }
        names[font.id] = ""                                   // claimed: no second attempt
        lock.unlock()
        var ps = ""
        if let url = AssetBundle.keyboard.url(forResource: font.file, withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            if let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
               let first = descs.first,
               let name = CTFontDescriptorCopyAttribute(first, kCTFontNameAttribute) as? String {
                ps = name
            }
        }
        lock.lock(); names[font.id] = ps; lock.unlock()
        return ps.isEmpty ? nil : ps
    }

    /// The registered font's name, or nil if it is not ready yet (never registers).
    static func readyName(_ font: KeyFont) -> String? {
        lock.lock(); defer { lock.unlock() }
        guard let n = names[font.id], !n.isEmpty else { return nil }
        return n
    }

    /// The chosen font, if the user owns it.
    static func chosen(_ s: KeyboardSettings) -> KeyFont? {
        guard s.keyFontID != "system", Premium.owns(Premium.fontPack.id, s) else { return nil }
        return all.first { $0.id == s.keyFontID }
    }

    /// The font for the keys of `language`, or nil for the system font. Only reads: the font is
    /// registered beforehand in the background.
    static func fontName(_ s: KeyboardSettings, language: KeyboardLanguage) -> String? {
        guard let f = chosen(s), f.languages.contains(language) else { return nil }
        return readyName(f)
    }
}
