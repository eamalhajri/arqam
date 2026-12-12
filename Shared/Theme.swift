import SwiftUI

/// The colours one theme uses. `background == nil` keeps iOS's own keyboard background.
struct Palette: Equatable {
    var background: Color?
    var key: Color          // letter keys
    var special: Color      // shift, delete, 123, return…
    var accent: Color       // selected choice in popups
    /// Forces light or dark text and icons; nil follows the iPhone.
    var scheme: ColorScheme?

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
