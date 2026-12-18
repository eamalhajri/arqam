import SwiftUI
import UIKit

/// Root view of the keyboard: either the keys or one of the panels.
struct KeyboardView: View {
    @ObservedObject var state: KeyboardState
    let engine: TouchEngine
    let perform: (KeyAction) -> Void

    @Environment(\.verticalSizeClass) private var vSize
    @Environment(\.colorScheme) private var systemScheme

    private var metrics: KeyboardMetrics {
        state.metrics(isPad: UIDevice.current.userInterfaceIdiom == .pad, compactHeight: vSize == .compact)
    }

    /// The chosen look, with the key font for the current language.
    private var currentPalette: Palette {
        var p = Palette.make(state.settings, system: systemScheme)
        p.font = KeyFonts.fontName(state.settings, language: state.language)
        return p
    }

    var body: some View {
        let palette = currentPalette
        GeometryReader { geo in
            let m = metrics
            panelContent(width: geo.size.width, m: m)
        }
        .background(background(palette))
        .environment(\.palette, palette)
        .colorScheme(forced: palette.scheme)
        .tint(palette.accent)
    }

    /// Exactly as before for themes without a picture (a plain colour); the picture layer is only
    /// added for themes that have one.
    @ViewBuilder private func background(_ palette: Palette) -> some View {
        if palette.hasPicture {
            KeyboardBackground(palette: palette).ignoresSafeArea()
        } else {
            (palette.background ?? .clear).ignoresSafeArea()
        }
    }

    @ViewBuilder private func panelContent(width: CGFloat, m: KeyboardMetrics) -> some View {
            switch state.panel {
            case .keys:
                KeysLayer(state: state, engine: engine, width: width, m: m, perform: perform)
            case .emoji:
                EmojiPanel(state: state, m: m, perform: perform)
            case .clipboard:
                ClipboardPanel(state: state, perform: perform)
                    .environment(\.layoutDirection, state.language.isRightToLeft ? .rightToLeft : .leftToRight)
            case .settings, .numberTypes, .languages:
                QuickPanel(state: state, panel: state.panel, perform: perform)
            }
    }
}

/// The theme's colour, with its picture (and the picture's dimming) when it has one.
private struct KeyboardBackground: View {
    let palette: Palette
    var body: some View {
        ZStack {
            (palette.background ?? .clear)
            if palette.hasPicture, let img = BackgroundImages.image(for: palette) {
                GeometryReader { g in
                    Image(uiImage: img).resizable().scaledToFill()
                        .frame(width: g.size.width, height: g.size.height).clipped()
                }
                if palette.dim > 0 { Color.black.opacity(palette.dim) }
            }
        }
    }
}

/// The drawn keys plus the touch surface on top.
private struct KeysLayer: View {
    @ObservedObject var state: KeyboardState
    let engine: TouchEngine
    let width: CGFloat
    let m: KeyboardMetrics
    let perform: (KeyAction) -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        let layout = state.layout(width: width, m: m)
        let effect = state.settings.keyPressEffect      // cached: recomputed only when something changes
        let keys = layout.keys
        ZStack(alignment: .topLeading) {
            KeyFacesLayer(touch: state.touch, keys: keys, m: m, palette: palette, effect: effect)
            TouchSurface(engine: engine, keys: keys, width: width, metrics: m)
            if let bar = layout.bar {
                // Above the touch surface so its buttons get their own taps.
                Group {
                    if state.isSearchingEmoji {
                        EmojiSearchHeader(state: state, m: m, perform: perform)
                    } else {
                        SuggestionBar(state: state, m: m, perform: perform)
                    }
                }
                // Arabic, Persian, Urdu: the bar reads from the right (first word and icons on the right).
                .environment(\.layoutDirection, state.language.isRightToLeft ? .rightToLeft : .leftToRight)
                .frame(width: bar.width, height: bar.height)
                .background(palette.bar)      // over a picture only: a band in the key colour
                .offset(x: bar.minX, y: bar.minY)
            }
            // Pop-ups go on top of everything (also over the top bar, which the number row's
            // pop-up covers), so nothing shows through them.
            PopupLayer(touch: state.touch, keys: keys, width: width, m: m, palette: palette, effect: effect)
        }
        .frame(width: width, alignment: .topLeading)
    }
}

/// The drawn keys. Redrawn on each press (pressed look), without touching the rest of the keyboard.
private struct KeyFacesLayer: View {
    @ObservedObject var touch: TouchState
    let keys: [KeySpec]
    let m: KeyboardMetrics
    let palette: Palette
    let effect: KeyPressEffect

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(keys) { key in
                KeyFace(key: key, m: m, palette: palette,
                        pressed: effect != .none && touch.pressedKeys.contains(key.id),
                        swipeOffset: key.kind == .space ? touch.spaceSwipeOffset : 0)
                    .equatable()                                 // only the key that changed redraws
                    .offset(x: key.frame.minX, y: key.frame.minY)
            }
        }
        .allowsHitTesting(false)                                 // touches go to the touch surface
    }
}

/// The pressed letter's callout and the long-press strip. They only draw: a finger landing on
/// them must still reach the key underneath, or fast typing loses letters.
private struct PopupLayer: View {
    @ObservedObject var touch: TouchState
    let keys: [KeySpec]
    let width: CGFloat
    let m: KeyboardMetrics
    let palette: Palette
    let effect: KeyPressEffect

    var body: some View {
        ZStack(alignment: .topLeading) {
            if effect == .popUp, touch.popup == nil {
                // The pressed letter pops up above the finger.
                ForEach(keys.filter { touch.pressedKeys.contains($0.id) && $0.showsCallout }) { key in
                    if let f = KeyboardLayout.calloutFrame(for: key, width: width, m: m) {
                        KeyCallout(label: key.label, m: m, palette: palette)
                            .frame(width: f.width, height: f.height)
                            .offset(x: f.minX, y: f.minY)
                    }
                }
            }
            if let popup = touch.popup {
                PopupStrip(popup: popup, m: m)
                    .environment(\.palette, palette)
                    .offset(x: popup.geometry.origin.x, y: popup.geometry.origin.y)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Key drawing

struct KeyFace: View, Equatable {
    let key: KeySpec
    let m: KeyboardMetrics
    let palette: Palette
    var pressed = false
    var swipeOffset: CGFloat = 0

    static func == (a: KeyFace, b: KeyFace) -> Bool {
        a.key == b.key && a.pressed == b.pressed && a.swipeOffset == b.swipeOffset && a.m == b.m
            && a.palette == b.palette
    }

    var body: some View {
        let radius = palette.cornerRadius(height: key.frame.height)
        let ink = palette.text ?? Color.primary
        ZStack {
            // A darker copy 1pt lower draws the key's bottom edge: much cheaper than .shadow().
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.black.opacity(0.35))
                .offset(y: 1)
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(background)
            if palette.border {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(ink.opacity(0.3), lineWidth: 1)
            }
            VStack(spacing: 0) {
                if let image = key.systemImage {
                    Image(systemName: image).font(.system(size: m.fontSize * 0.8))
                } else {
                    Text(key.label)
                        .font(Self.font(palette.font, size: m.fontSize * key.fontScale * (isArabic ? 0.92 : 1)))
                        .lineLimit(1).minimumScaleFactor(0.4)
                        // Arabic letters hang below the line (ج ع ي س…): lift them so they sit centred.
                        .offset(y: isArabic ? -m.fontSize * key.fontScale * 0.12 : 0)
                        .foregroundColor(key.kind == .space ? ink.opacity(0.6) : ink)
                        .environment(\.layoutDirection, .leftToRight)
                }
                if let caption = key.caption {
                    Text(caption)
                        .font(.system(size: max(9, m.fontSize * 0.42), weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .padding(.horizontal, 2)
            .offset(x: swipeOffset)
        }
        // Return wears the theme's accent colour with a symbol that stays readable on it.
        .foregroundColor(key.kind == .returnKey ? palette.returnText : ink)
        .frame(width: max(key.frame.width, 1), height: key.frame.height)
        .clipShape(Rectangle().inset(by: key.kind == .space ? 0 : -20))   // only the space bar clips (swipe)
    }

    /// The theme's key font (from the Font Pack), or the system font.
    static func font(_ name: String?, size: CGFloat) -> Font {
        if let name { return .custom(name, fixedSize: size) }
        return .system(size: size)
    }

    private var isArabic: Bool {
        key.label.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) || (0xFB50...0xFDFF).contains($0.value) }
    }

    private var background: Color {
        let light = palette.key
        let grey = palette.special
        if key.on { return light }
        if key.kind == .returnKey { return pressed ? palette.accent.opacity(0.7) : palette.accent }
        switch key.style {
        case .normal:  return pressed ? grey : light
        case .special: return pressed ? light : grey
        }
    }
}

/// The long-press choices. Drawn inside the keyboard (iOS clips keyboard extensions at their top edge).
struct PopupStrip: View {
    let popup: KeyPopup
    let m: KeyboardMetrics
    @Environment(\.palette) private var palette

    var body: some View {
        let g = popup.geometry
        ZStack(alignment: .topLeading) {
            ForEach(Array(popup.options.enumerated()), id: \.offset) { i, opt in
                let f = g.cellFrame(i)
                let selected = i == popup.selected
                VStack(spacing: 1) {
                    if let image = opt.systemImage {
                        Image(systemName: image).font(.system(size: m.fontSize * 0.8))
                    } else {
                        Text(opt.label).font(.system(size: m.fontSize * 1.05, weight: .medium))
                            .lineLimit(1).minimumScaleFactor(0.5)
                    }
                    if let caption = opt.caption ?? (opt.systemImage != nil ? opt.label : nil) {
                        Text(caption).font(.system(size: 9, weight: .medium)).opacity(0.75).lineLimit(1)
                    }
                }
                // Each choice is its own key-like tile with a gap around it; the one under the
                // finger is filled with the accent colour.
                .frame(width: g.cell.width - 4, height: g.cell.height - 4)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? palette.accent : Color.primary.opacity(0.08)))
                .foregroundColor(selected ? .white : .primary)
                .offset(x: f.minX + 2, y: f.minY + 2)
            }
        }
        .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(palette.key)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.4), radius: 6, x: 0, y: 3))
        .allowsHitTesting(false)
    }
}

/// Key press effect "Pop-up": the pressed letter, bigger, just above the finger.
struct KeyCallout: View {
    let label: String
    let m: KeyboardMetrics
    let palette: Palette

    var body: some View {
        Text(label)
            .font(KeyFace.font(palette.font, size: m.fontSize * 1.25))
            .lineLimit(1).minimumScaleFactor(0.5)
            .environment(\.layoutDirection, .leftToRight)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: palette.shape == .square ? 3 : 9, style: .continuous)
                .fill(palette.key)
                .shadow(color: .black.opacity(0.3), radius: 3, x: 0, y: 1))
            .foregroundColor(palette.text ?? .primary)
            .allowsHitTesting(false)
    }
}
