import SwiftUI
import UIKit

// Paid looks: theme packs, custom themes, key sounds and key fonts.
// Theme definitions come from premium-themes.json; their colours were checked so the letters stay
// easy to read (contrast 7:1 or better) over every part of the background.

/// How the keys are cut.
enum KeyShape: String, Codable, CaseIterable, Identifiable {
    case rounded, square, pill
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rounded: return loc("Rounded")
        case .square:  return loc("Square")
        case .pill:    return loc("Round")
        }
    }
}

/// One paid theme.
struct PremiumTheme: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let art: String?          // background picture (art-<id>.jpg); nil = a plain colour
    let bg: String            // background colour (#rrggbbaa)
    let key: String
    let special: String
    let ink: String           // letters
    let accent: String        // Return key
    let retInk: String        // Return key's symbol
    let bar: String           // band behind the top bar, so its icons stay readable
    let shape: KeyShape
    let border: Bool
    let dim: Double
}

/// A paid pack: one purchase unlocks all its themes (or its sounds / fonts).
struct StorePack: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let sub: String
    let icon: String
    let price: String         // shown only until the App Store price has loaded
    let themes: [String]
}

/// A theme the user made in the theme maker.
struct CustomTheme: Codable, Identifiable, Equatable {
    enum Background: String, Codable, CaseIterable, Identifiable {
        case photo, color, gradient, art
        var id: String { rawValue }
        var title: String {
            switch self {
            case .photo: return loc("Photo")
            case .color: return loc("Colour")
            case .gradient: return loc("Gradient")
            case .art: return loc("Art")
            }
        }
    }
    var id: String = UUID().uuidString
    var name: String = loc("My theme")
    var background: Background = .art
    var color: String = "#1d2b4f"
    var gradientFrom: String = "#ff5f6d"
    var gradientTo: String = "#ffc371"
    var art: String = "goldstar"
    var hasPhoto: Bool = false
    /// Average colour of the photo, to choose readable letters.
    var photoAverage: String? = nil
    var blur: Double = 0
    var dim: Double = 0.1
    var key: String = "#122844"
    var keyAlpha: Double = 0.92
    /// "auto" = Arqam picks black or white, whichever is easier to read.
    var ink: String = "auto"
    var accent: String = "#d4af37"
    var shape: KeyShape = .rounded
    var border: Bool = true
    /// When the background file was last written (so the keyboard reloads it).
    var savedAt: Double = 0

    /// File in the App Group container with the finished background (blur already applied).
    var imageFile: String? { background == .color ? nil : "custom-\(id).jpg" }

    /// The colour under the keys, used for the readability check.
    var baseColor: String {
        switch background {
        case .photo: return photoAverage ?? "#555555"
        case .color: return color
        case .gradient: return HexColor.mix(gradientFrom, gradientTo, 0.5)
        case .art: return Premium.artBase[art] ?? "#333333"
        }
    }

    /// Colours after the readability check.
    var resolved: (key: String, special: String, ink: String, retInk: String, bar: String, inkChanged: Bool, ratio: Double) {
        let effKey = HexColor.mix(baseColor, key, keyAlpha)
        let ink = HexColor.bestInk(on: effKey, preferred: self.ink)
        let special = HexColor.mix(key, ink, 0.1)
        let barAlpha = max(keyAlpha - 0.2, 0.7)
        return (HexColor.withAlpha(key, keyAlpha), HexColor.withAlpha(special, keyAlpha), ink,
                HexColor.contrast(accent, "#ffffff") >= 3 ? "#ffffff" : "#1c1c1e",
                HexColor.withAlpha(key, barAlpha),
                self.ink != "auto" && self.ink.lowercased() != ink.lowercased(),
                HexColor.contrast(ink, effKey))
    }
}

extension CustomTheme {
    enum CodingKeys: String, CodingKey {
        case id, name, background, color, gradientFrom, gradientTo, art, hasPhoto, photoAverage, blur, dim
        case key, keyAlpha, ink, accent, shape, border, savedAt
    }
    /// Tolerant: a field missing from older saved data takes its default (never loses the theme).
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ d: T) -> T { ((try? c.decodeIfPresent(T.self, forKey: k)) ?? nil) ?? d }
        id = v(.id, id); name = v(.name, name); background = v(.background, background); color = v(.color, color)
        gradientFrom = v(.gradientFrom, gradientFrom); gradientTo = v(.gradientTo, gradientTo); art = v(.art, art)
        hasPhoto = v(.hasPhoto, hasPhoto); photoAverage = v(.photoAverage, photoAverage); blur = v(.blur, blur)
        dim = v(.dim, dim); key = v(.key, key); keyAlpha = v(.keyAlpha, keyAlpha); ink = v(.ink, ink)
        accent = v(.accent, accent); shape = v(.shape, shape); border = v(.border, border); savedAt = v(.savedAt, savedAt)
    }
}

enum Premium {
    private struct File: Codable {
        let packs: [StorePack]
        let themes: [PremiumTheme]
        let arts: [String: String]
    }
    private static let file: File = {
        guard let url = Bundle.main.url(forResource: "premium-themes", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else {
            return File(packs: [], themes: [], arts: [:])
        }
        return f
    }()

    /// Theme packs, in the order shown.
    static var themePacks: [StorePack] { file.packs }
    static let themes: [String: PremiumTheme] = Dictionary(uniqueKeysWithValues: file.themes.map { ($0.id, $0) })
    /// Background pictures and their main colour.
    static var artBase: [String: String] { file.arts }
    static var artNames: [String] { file.packs.flatMap(\.themes).compactMap { themes[$0]?.art }.uniqued() }

    static let soundPack = StorePack(id: "sounds", name: "Sound Pack", sub: "9 more key sounds. Tap any sound to hear it.",
                                     icon: "speaker.wave.2.fill", price: "0.300 OMR", themes: [])
    static let fontPack = StorePack(id: "fonts", name: "Font Pack", sub: "9 Arabic and English fonts for your keys",
                                    icon: "textformat", price: "0.300 OMR", themes: [])
    static let plusID = "plus"
    /// Every purchasable pack id (Arqam Plus unlocks all of them).
    static var allPackIDs: [String] { themePacks.map(\.id) + [soundPack.id, fontPack.id] }

    static func pack(ofTheme id: String) -> StorePack? { themePacks.first { $0.themes.contains(id) } }

    static func owns(_ packID: String, _ s: KeyboardSettings) -> Bool { s.plus || s.ownedPacks.contains(packID) }

    static func ownsTheme(_ id: String, _ s: KeyboardSettings) -> Bool {
        guard let pack = pack(ofTheme: id) else { return false }
        return owns(pack.id, s)
    }

    static var themeCount: Int { themePacks.reduce(0) { $0 + $1.themes.count } }
}

/// Where the pictures, sounds and fonts live: they ship once, inside the keyboard, and the app
/// reads them from there.
enum AssetBundle {
    static let keyboard: Bundle = {
        if Bundle.main.bundleURL.pathExtension == "appex" { return .main }
        if let url = Bundle.main.builtInPlugInsURL?.appendingPathComponent("ArqamKeyboard.appex"),
           let b = Bundle(url: url) { return b }
        return .main
    }()

    static func artURL(_ name: String) -> URL? { keyboard.url(forResource: "art-\(name)", withExtension: "jpg") }

    /// The shared App Group folder (custom theme backgrounds).
    static var groupFolder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SettingsStore.appGroupID)
    }
}

/// Keeps only the background picture in use in memory. Drawing never loads anything: it only
/// reads a picture that `preload` has already read and decoded in the background.
enum BackgroundImages {
    private static let lock = NSLock()
    private static var cached: (name: String, image: UIImage)?

    private static func key(art: String?, custom: String?, version: Double) -> (String, URL?)? {
        if let art { return ("art:" + art, AssetBundle.artURL(art)) }
        if let custom { return ("custom:\(custom)\(version)", AssetBundle.groupFolder?.appendingPathComponent(custom)) }
        return nil
    }

    /// The decoded picture for this palette, if it is ready.
    static func image(for palette: Palette) -> UIImage? {
        guard let (name, _) = key(art: palette.art, custom: palette.customImage, version: palette.imageVersion) else { return nil }
        lock.lock(); defer { lock.unlock() }
        return cached?.name == name ? cached?.image : nil
    }

    /// Reads and decodes the chosen theme's picture (call off the main thread). Returns true if a
    /// new picture became ready.
    @discardableResult
    static func preload(_ s: KeyboardSettings) -> Bool {
        var art: String?, custom: String?, version = 0.0
        if let style = s.styleTheme {
            if style.hasPrefix("p:"), let t = Premium.themes[String(style.dropFirst(2))], Premium.ownsTheme(t.id, s) {
                art = t.art
            } else if style.hasPrefix("c:"), s.plus, let c = s.customThemes.first(where: { "c:" + $0.id == style }) {
                custom = c.imageFile; version = c.savedAt
            }
        }
        guard let (name, url) = key(art: art, custom: custom, version: version) else {
            lock.lock(); cached = nil; lock.unlock()     // no picture: free the memory
            return false
        }
        lock.lock(); let have = cached?.name == name; lock.unlock()
        if have { return false }
        guard let url, let raw = UIImage(contentsOfFile: url.path) else { return false }
        let img = raw.preparingForDisplay() ?? raw
        lock.lock(); cached = (name, img); lock.unlock()
        return true
    }
}

/// Colour maths on "#rrggbb" / "#rrggbbaa" strings, for the readability check.
enum HexColor {
    static func rgba(_ hex: String) -> (Double, Double, Double, Double) {
        var h = hex.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        if h.count == 6 { h += "ff" }
        let n = UInt64(h, radix: 16) ?? 0
        return (Double((n >> 24) & 255), Double((n >> 16) & 255), Double((n >> 8) & 255), Double(n & 255) / 255)
    }
    static func hex(_ r: Double, _ g: Double, _ b: Double) -> String {
        String(format: "#%02x%02x%02x", Int(max(0, min(255, r.rounded()))), Int(max(0, min(255, g.rounded()))),
               Int(max(0, min(255, b.rounded()))))
    }
    /// a → b by t (0…1); alpha ignored.
    static func mix(_ a: String, _ b: String, _ t: Double) -> String {
        let x = rgba(a), y = rgba(b)
        return hex(x.0 + (y.0 - x.0) * t, x.1 + (y.1 - x.1) * t, x.2 + (y.2 - x.2) * t)
    }
    static func withAlpha(_ c: String, _ a: Double) -> String {
        let x = rgba(c)
        return hex(x.0, x.1, x.2) + String(format: "%02x", Int((max(0, min(1, a)) * 255).rounded()))
    }
    static func luminance(_ c: String) -> Double {
        let x = rgba(c)
        func f(_ v: Double) -> Double { let s = v / 255; return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(x.0) + 0.7152 * f(x.1) + 0.0722 * f(x.2)
    }
    static func contrast(_ a: String, _ b: String) -> Double {
        let x = luminance(a), y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
    /// The preferred letter colour if it is easy to read (4.5:1), otherwise white or near-black.
    static func bestInk(on bg: String, preferred: String) -> String {
        if preferred != "auto", contrast(preferred, bg) >= 4.5 { return preferred }
        return contrast("#ffffff", bg) >= contrast("#1c1c1e", bg) ? "#ffffff" : "#1c1c1e"
    }
    static func color(_ c: String) -> Color {
        let x = rgba(c)
        return Color(red: x.0 / 255, green: x.1 / 255, blue: x.2 / 255, opacity: x.3)
    }
    /// For ColorPicker bindings.
    static func string(from color: Color) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return hex(Double(r * 255), Double(g * 255), Double(b * 255))
    }
}

extension Array where Element: Hashable {
    func uniqued() -> [Element] { var seen = Set<Element>(); return filter { seen.insert($0).inserted } }
}
