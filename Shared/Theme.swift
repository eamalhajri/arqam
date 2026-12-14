import SwiftUI

/// The colours one theme uses. `background == nil` keeps iOS's own keyboard background.
struct Palette: Equatable {
    var background: Color?
    var key: Color          // letter keys
    var special: Color      // shift, delete, 123, return…
    var accent: Color       // selected choice in popups
    /// Forces light or dark text and icons; nil follows the iPhone.
    var scheme: ColorScheme?

    // Paid and custom themes
    /// Letters on the keys; nil = the normal text colour.
    var text: Color? = nil
    /// The Return key's symbol.
    var returnText: Color = .white
    /// Band behind the top bar over a picture, so its icons stay readable.
    var bar: Color? = nil
    /// Background picture from a paid theme (art-<name>.jpg in the keyboard).
    var art: String? = nil
    /// Background picture of a custom theme (file in the App Group folder).
    var customImage: String? = nil
    var imageVersion: Double = 0
    /// Darkens the picture.
    var dim: Double = 0
    var shape: KeyShape = .rounded
    var border: Bool = false
    /// PostScript name of the key font; nil = the system font.
    var font: String? = nil

    var hasPicture: Bool { art != nil || customImage != nil }

    /// The look the user chose: a paid theme, a custom theme or a free one.
    static func make(_ s: KeyboardSettings, system: ColorScheme) -> Palette {
        if let style = s.styleTheme {
            if style.hasPrefix("p:"), let t = Premium.themes[String(style.dropFirst(2))], Premium.ownsTheme(t.id, s) {
                return Palette(premium: t)
            }
            if style.hasPrefix("c:"), s.plus, let c = s.customThemes.first(where: { "c:" + $0.id == style }) {
                return Palette(custom: c)
            }
        }
        return make(s.theme, system: system)
    }

    init(background: Color?, key: Color, special: Color, accent: Color, scheme: ColorScheme?) {
        self.background = background; self.key = key; self.special = special
        self.accent = accent; self.scheme = scheme
    }

    init(premium t: PremiumTheme) {
        self.init(background: HexColor.color(t.bg), key: HexColor.color(t.key), special: HexColor.color(t.special),
                  accent: HexColor.color(t.accent), scheme: HexColor.luminance(t.ink) > 0.5 ? .dark : .light)
        text = HexColor.color(t.ink)
        returnText = HexColor.color(t.retInk)
        bar = t.art != nil ? HexColor.color(t.bar) : nil
        art = t.art
        dim = t.dim
        shape = t.shape
        border = t.border
    }

    init(custom c: CustomTheme) {
        let r = c.resolved
        self.init(background: HexColor.color(c.background == .color ? c.color : c.baseColor), key: HexColor.color(r.key),
                  special: HexColor.color(r.special), accent: HexColor.color(c.accent),
                  scheme: HexColor.luminance(r.ink) > 0.5 ? .dark : .light)
        text = HexColor.color(r.ink)
        returnText = HexColor.color(r.retInk)
        bar = c.background == .color ? nil : HexColor.color(r.bar)
        customImage = c.imageFile
        imageVersion = c.savedAt
        dim = c.dim
        shape = c.shape
        border = c.border
    }

    /// Corner radius of a key of this height.
    func cornerRadius(height: CGFloat, normal: CGFloat = 9) -> CGFloat {
        switch shape {
        case .rounded: return normal
        case .square:  return min(3, normal)
        case .pill:    return height / 2
        }
    }

    static func make(_ theme: KeyboardTheme, system: ColorScheme) -> Palette {
        func rgb(_ hex: UInt32) -> Color {
            Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
        }
        let lightKeys = Palette(background: nil, key: .white, special: Color(white: 0.68),
                                accent: .accentColor, scheme: nil)
        let darkKeys = Palette(background: nil, key: Color(white: 0.42), special: Color(white: 0.27),
                               accent: .accentColor, scheme: nil)
        switch theme {
        case .system:
            return system == .dark ? darkKeys : lightKeys
        case .light:
            var p = lightKeys; p.background = rgb(0xD1D3D9); p.scheme = .light; return p
        case .dark:
            var p = darkKeys; p.background = rgb(0x2B2B2D); p.scheme = .dark; return p
        case .ocean:
            return Palette(background: rgb(0x0F2233), key: rgb(0x23435E), special: rgb(0x16324A),
                           accent: rgb(0x2E9BD6), scheme: .dark)
        case .sand:
            return Palette(background: rgb(0xE8DCC6), key: rgb(0xFBF6EC), special: rgb(0xCDBA98),
                           accent: rgb(0xB5651D), scheme: .light)
        case .mint:
            return Palette(background: rgb(0xD5EDE3), key: .white, special: rgb(0xA6D3C1),
                           accent: rgb(0x0F9D74), scheme: .light)
        case .glass:
            // See-through keys over iOS's own blurred keyboard background; follows light/dark.
            return system == .dark
                ? Palette(background: nil, key: Color.white.opacity(0.2), special: Color.white.opacity(0.09),
                          accent: .accentColor, scheme: nil)
                : Palette(background: nil, key: Color.white.opacity(0.7), special: Color.black.opacity(0.08),
                          accent: .accentColor, scheme: nil)
        case .graphite:
            return Palette(background: rgb(0x1C1C1E), key: rgb(0x3A3A3C), special: rgb(0x2C2C2E),
                           accent: rgb(0xFF9F0A), scheme: .dark)
        case .midnight:
            return Palette(background: rgb(0x0B1020), key: rgb(0x1E2747), special: rgb(0x141B35),
                           accent: rgb(0x7C8CFF), scheme: .dark)
        case .forest:
            return Palette(background: rgb(0x0F1F17), key: rgb(0x21402F), special: rgb(0x183324),
                           accent: rgb(0x34C77B), scheme: .dark)
        case .gold:
            return Palette(background: rgb(0x17130F), key: rgb(0x2E2720), special: rgb(0x231D17),
                           accent: rgb(0xD4A24C), scheme: .dark)
        case .rose:
            return Palette(background: rgb(0xF6E3E7), key: .white, special: rgb(0xE6BFC9),
                           accent: rgb(0xD6336C), scheme: .light)
        }
    }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette.make(.system, system: .light)
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

extension View {
    /// Applies a theme's light/dark override, if it has one.
    @ViewBuilder func colorScheme(forced scheme: ColorScheme?) -> some View {
        if let scheme { self.environment(\.colorScheme, scheme) } else { self }
    }
}
