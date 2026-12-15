import SwiftUI

/// Key sounds: the free iPhone click and the Sound Pack. Tap any sound to hear it.
struct KeySoundsView: View {
    @Binding var settings: KeyboardSettings
    @EnvironmentObject var store: Store
    @State private var buy: BuyFocus?
    /// The sound being tried on the test keys (any sound, also before buying).
    @State private var trying: String?

    private var owned: Bool { Premium.owns(Premium.soundPack.id, settings) }

    var body: some View {
        List {
            Section {
                SoundTestKeys(soundID: trying ?? KeySounds.current(settings))
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            } header: {
                Text("Try it")
            } footer: {
                Text("Tap a sound below, then type on these keys to hear it. Any sound can be tried before buying.")
            }
            if !owned {
                Section { PackOffer(pack: Premium.soundPack, symbol: "speaker.wave.2.fill") { buy = .pack(Premium.soundPack.id, preview: nil) } }
            }
            Section {
                Toggle("Sound on key press", isOn: $settings.keySound)
            }
            Section {
                ForEach(KeySounds.all) { sound in
                    Button { tap(sound) } label: { row(sound) }
                        .buttonStyle(.plain)
                }
            } footer: {
                Text("Sounds play when you touch a key. They need Full Access and follow the silent switch.")
            }
        }
        .navigationTitle("Key sounds")
        .sheet(item: $buy) { BuySheet(focus: $0, settings: $settings) }
    }

    private func row(_ s: KeySounds.Sound) -> some View {
        let usable = s.isFree || owned
        let selected = settings.keySound && KeySounds.current(settings) == s.id
        let tried = (trying ?? KeySounds.current(settings)) == s.id
        return HStack(spacing: 12) {
            Image(systemName: s.symbol).font(.system(size: 17, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.accentColor.opacity(0.14)))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(loc(s.name)).font(.body.weight(.semibold))
                Text(loc(s.detail)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if selected {
                Image(systemName: "checkmark").font(.headline).foregroundStyle(Color.accentColor)
            } else if tried {
                Image(systemName: "keyboard").font(.subheadline).foregroundStyle(Color.accentColor)
            } else {
                HStack(spacing: 4) {
                    if !usable { Image(systemName: "lock.fill").font(.caption) }
                    Image(systemName: "play.fill").font(.caption)
                }
                .foregroundStyle(usable ? Color.accentColor : Color.secondary)
            }
        }
        .contentShape(Rectangle())
    }

    private func tap(_ s: KeySounds.Sound) {
        // A short sample: two letters and a space.
        KeySounds.play(s.id, kind: .letter)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { KeySounds.play(s.id, kind: .letter) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { KeySounds.play(s.id, kind: .modifier) }
        trying = s.id
        if s.isFree || owned {
            settings.keySoundID = s.id
            settings.keySound = true
        }
    }
}

/// A small keyboard that plays a sound on every key, to try it before choosing or buying.
private struct SoundTestKeys: View {
    let soundID: String
    @State private var typed = ""

    private static let rows = ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]

    var body: some View {
        VStack(spacing: 6) {
            Text(typed.isEmpty ? loc("Type here to hear the sound") : typed)
                .font(.callout).lineLimit(1).truncationMode(.head)
                .foregroundStyle(typed.isEmpty ? Color.white.opacity(0.45) : .white)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .padding(.horizontal, 10)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.black))
            ForEach(Self.rows, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(Array(row), id: \.self) { ch in key(String(ch), kind: .letter) { typed.append(ch) } }
                }
            }
            HStack(spacing: 4) {
                key("⌫", kind: .delete, width: 52) { if !typed.isEmpty { typed.removeLast() } }
                key(loc("space"), kind: .modifier) { typed.append(" ") }
                key("⏎", kind: .returnKey, width: 52) { typed = "" }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(white: 0.17)))
        .environment(\.layoutDirection, .leftToRight)
    }

    private func key(_ label: String, kind: KeySounds.Kind, width: CGFloat? = nil, action: @escaping () -> Void) -> some View {
        Button {
            KeySounds.play(soundID, kind: kind)
            action()
        } label: {
            Text(label).font(.system(size: 16, weight: .medium)).foregroundStyle(.white)
                .frame(maxWidth: width == nil ? .infinity : width).frame(height: 38)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(white: 0.33)))
        }
        .buttonStyle(.plain)
    }
}

/// Key fonts: the letters on the keys. Tap any font to try it on the keys at the top.
struct KeyFontsView: View {
    @Binding var settings: KeyboardSettings
    @EnvironmentObject var store: Store
    @State private var trying: String?
    @State private var buy: BuyFocus?
    /// Fonts are registered once in the background; cards use the system font until then.
    @State private var fontsReady = false

    private var owned: Bool { Premium.owns(Premium.fontPack.id, settings) }
    private var current: String { owned || settings.keyFontID == "system" ? settings.keyFontID : "system" }

    var body: some View {
        let shown = KeyFonts.all.first { $0.id == (trying ?? current) } ?? KeyFonts.all[0]
        ScrollView {
            VStack(spacing: 14) {
                FontPreview(font: shown, status: status(shown))
                if !owned {
                    PackOffer(pack: Premium.fontPack, symbol: "textformat") { buy = .pack(Premium.fontPack.id, preview: nil) }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(KeyFonts.all) { f in
                        Button { tap(f) } label: { card(f) }.buttonStyle(.plain)
                    }
                }
                // A fixed light note, readable with any app or keyboard theme.
                HStack(spacing: 10) {
                    Image(systemName: "info.circle.fill").foregroundStyle(.orange)
                    Text("Text you type in other apps uses that app’s own font.")
                        .foregroundStyle(Color(red: 0.24, green: 0.16, blue: 0))
                }
                .font(.footnote.weight(.medium))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(red: 1, green: 0.95, blue: 0.86)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(red: 1, green: 0.81, blue: 0.5)))
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Key fonts")
        .id(fontsReady)
        .task {
            guard !fontsReady else { return }
            await Task.detached(priority: .userInitiated) { for f in KeyFonts.all { KeyFonts.register(f) } }.value
            fontsReady = true
        }
        .sheet(item: $buy) { focus in
            BuySheet(focus: focus, settings: $settings) { unlocked in
                if unlocked, let trying { settings.keyFontID = trying; self.trying = nil }
            }
        }
    }

    private func status(_ f: KeyFonts.KeyFont) -> String {
        if f.id == current { return "✓ " + loc("In use") }
        return f.isFree || owned ? "" : "🔒 " + loc("Preview")
    }

    private func card(_ f: KeyFonts.KeyFont) -> some View {
        let selected = f.id == current
        return VStack(alignment: .leading, spacing: 3) {
            Text("أرقام Aa ١٢٣").font(FontPreview.font(f, size: 22)).lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 4) {
                Text(loc(f.name)).font(.subheadline.weight(.semibold))
                if !(f.isFree || owned) { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary) }
                Spacer()
                if selected { Image(systemName: "checkmark").font(.subheadline.bold()).foregroundStyle(Color.accentColor) }
            }
            Text(loc(f.detail)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .stroke(selected ? Color.accentColor : (trying == f.id ? Color.secondary : .clear), lineWidth: 2))
    }

    private func tap(_ f: KeyFonts.KeyFont) {
        if f.isFree || owned {
            settings.keyFontID = f.id
            trying = nil
        } else {
            trying = f.id
        }
    }
}

/// Display-only keys in the font being tried.
private struct FontPreview: View {
    let font: KeyFonts.KeyFont
    let status: String

    static func font(_ f: KeyFonts.KeyFont, size: CGFloat) -> Font {
        if let name = KeyFonts.readyName(f) { return .custom(name, fixedSize: size) }
        return .system(size: size)
    }

    var body: some View {
        VStack(spacing: 5) {
            keys(Array("ضصثقفغعهخح").map(String.init), rtl: true)
            keys(Array("شسيبلاتنمك").map(String.init), rtl: true)
            keys(Array("QWERTYUIOP").map(String.init), rtl: false)
            keys(Array("١٢٣٤٥67890").map(String.init), rtl: false)
            Text(loc(font.name) + (status.isEmpty ? "" : " · " + status)).font(.caption).foregroundStyle(.white.opacity(0.75))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(white: 0.11)))
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(loc(font.name))
    }

    private func keys(_ chars: [String], rtl: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(chars.enumerated()), id: \.offset) { _, c in
                Text(c).font(Self.font(font, size: 19)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(white: 0.23)))
            }
        }
        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
    }
}

/// "Sound Pack · 9 more key sounds" with its price.
struct PackOffer: View {
    let pack: StorePack
    let symbol: String
    let onBuy: () -> Void
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title2).foregroundStyle(Color.accentColor).frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(loc(pack.name)).font(.headline)
                Text(loc(pack.sub)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(store.price(pack.id, fallback: pack.price), action: onBuy)
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).font(.footnote.bold())
        }
    }
}
