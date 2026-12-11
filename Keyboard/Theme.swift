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
