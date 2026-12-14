import SwiftUI
import UIKit

// MARK: - Theme ids

/// A theme's id: a free theme's name ("dark"), "p:<id>" for a paid theme, "c:<id>" for a custom one.
enum ThemeID {
    static func current(_ s: KeyboardSettings) -> String { s.styleTheme ?? s.theme.rawValue }

    /// The theme's look, whether or not it is owned (for previews).
    static func palette(_ id: String, _ s: KeyboardSettings, scheme: ColorScheme) -> Palette {
        if id.hasPrefix("p:"), let t = Premium.themes[String(id.dropFirst(2))] { return Palette(premium: t) }
        if id.hasPrefix("c:"), let c = custom(id, s) { return Palette(custom: c) }
        return Palette.make(KeyboardTheme(rawValue: id) ?? .system, system: scheme)
    }

    static func custom(_ id: String, _ s: KeyboardSettings) -> CustomTheme? {
        s.customThemes.first { "c:" + $0.id == id }
    }

    static func name(_ id: String, _ s: KeyboardSettings) -> String {
        if id.hasPrefix("p:"), let t = Premium.themes[String(id.dropFirst(2))] { return loc(t.name) }
        if id.hasPrefix("c:") { return custom(id, s)?.name ?? "" }
        return (KeyboardTheme(rawValue: id) ?? .system).title
    }

    static func isLocked(_ id: String, _ s: KeyboardSettings) -> Bool {
        id.hasPrefix("p:") && !Premium.ownsTheme(String(id.dropFirst(2)), s)
    }

    static func select(_ id: String, _ s: inout KeyboardSettings) {
        if id.hasPrefix("p:") || id.hasPrefix("c:") {
            s.styleTheme = id
        } else {
            s.theme = KeyboardTheme(rawValue: id) ?? .system
            s.styleTheme = nil
        }
    }
}

/// Small pictures for the theme tiles (thumbnails in the app; custom ones from the shared folder).
enum ThumbImages {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(for p: Palette) -> UIImage? {
        if let art = p.art {
            let key = "a:" + art as NSString
            if let img = cache.object(forKey: key) { return img }
            guard let path = Bundle.main.path(forResource: "thumb-\(art)", ofType: "jpg"),
                  let img = UIImage(contentsOfFile: path) else { return nil }
            cache.setObject(img, forKey: key)
            return img
        }
        if let file = p.customImage {
            let key = "c:\(file)\(p.imageVersion)" as NSString
            if let img = cache.object(forKey: key) { return img }
            guard let url = AssetBundle.groupFolder?.appendingPathComponent(file),
                  let full = UIImage(contentsOfFile: url.path) else { return nil }
            let img = full.preparingThumbnail(of: CGSize(width: 360, height: 360 * full.size.height / max(full.size.width, 1))) ?? full
            cache.setObject(img, forKey: key)
            return img
        }
        return nil
    }
}

// MARK: - Themes screen

enum BuyFocus: Identifiable {
    case pack(String, preview: String?)
    case plus
    case maker

    var id: String {
        switch self {
        case .pack(let p, let v): return "pack:\(p):\(v ?? "")"
        case .plus: return "plus"
        case .maker: return "maker"
        }
    }
}

/// Themes: tabs for each group, sideways rows on "All", a grid for one group.
struct ThemesView: View {
    @Binding var settings: KeyboardSettings
    @EnvironmentObject var store: Store
    @Environment(\.colorScheme) private var scheme
    @State private var tab = "all"
    @State private var buy: BuyFocus?
    @State private var editing: CustomTheme?

    private var tabs: [(id: String, title: String, icon: String)] {
        var t: [(id: String, title: String, icon: String)] = [(id: "all", title: loc("All"), icon: "✦"),
                                                              (id: "free", title: loc("Free"), icon: "🎁")]
        for p in Premium.themePacks { t.append((id: p.id, title: loc(p.name), icon: p.icon)) }
        if !settings.customThemes.isEmpty { t.append((id: "mine", title: loc("Mine"), icon: "✎")) }
        return t
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                switch tab {
                case "all": allTab
                case "free": grid(KeyboardTheme.allCases.map(\.rawValue), header: AnyView(
                    Text("Included with Arqam, always free.").font(.footnote).foregroundStyle(.secondary)))
                case "mine": grid(settings.customThemes.map { "c:" + $0.id }, header: AnyView(createButton))
                default:
                    if let pack = Premium.themePacks.first(where: { $0.id == tab }) {
                        grid(pack.themes.map { "p:" + $0 }, header: AnyView(PackBanner(pack: pack, settings: settings) {
                            buy = .pack(pack.id, preview: "p:" + (pack.themes.first ?? ""))
                        }))
                    }
                }
            }
            .padding(16)
        }
        .safeAreaInset(edge: .top, spacing: 0) { tabBar }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Themes")
        .sheet(item: $buy) { focus in
            BuySheet(focus: focus, settings: $settings) { unlocked in
                if unlocked, case .pack(_, let preview?) = focus { ThemeID.select(preview, &settings) }
            }
        }
        .sheet(item: $editing) { draft in
            NavigationStack { ThemeMakerView(settings: $settings, draft: draft) }
        }
    }

    private var tabBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(tabs, id: \.id) { t in
                        Button {
                            withAnimation(.snappy) { tab = t.id; proxy.scrollTo(t.id, anchor: .center) }
                        } label: {
                            HStack(spacing: 5) { Text(t.icon); Text(t.title) }
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 13).padding(.vertical, 7)
                                .background(Capsule().fill(tab == t.id ? Color.accentColor : Color(.secondarySystemGroupedBackground)))
                                .foregroundStyle(tab == t.id ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .id(t.id)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
            }
            .background(.bar)
        }
    }

    @ViewBuilder private var allTab: some View {
        let current = ThemeID.current(settings)
        HStack(spacing: 12) {
            ThemeThumb(id: current, settings: settings).frame(width: 110)
            VStack(alignment: .leading, spacing: 2) {
                Text("Now using").font(.caption).foregroundStyle(.secondary)
                Text(ThemeID.name(current, settings)).font(.headline)
            }
            Spacer()
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))

        createButton

        if !settings.plus {
            Button { buy = .plus } label: { PlusBar(price: store.plusPrice) }.buttonStyle(.plain)
        }

        if !settings.customThemes.isEmpty {
            shelf(title: loc("My themes"), count: settings.customThemes.count, ids: settings.customThemes.map { "c:" + $0.id },
                  trailing: AnyView(seeAll("mine")))
        }
        shelf(title: loc("Free"), count: KeyboardTheme.allCases.count, ids: KeyboardTheme.allCases.map(\.rawValue),
              trailing: AnyView(seeAll("free")))
        ForEach(Premium.themePacks) { pack in
            shelf(title: loc(pack.name), count: pack.themes.count, ids: pack.themes.map { "p:" + $0 },
                  trailing: AnyView(HStack(spacing: 8) {
                      PriceChip(text: Premium.owns(pack.id, settings) ? "✓ " + loc("Owned") : store.price(pack.id, fallback: pack.price))
                      seeAll(pack.id)
                  }))
        }
    }

    private var createButton: some View {
        Button {
            editing = CustomTheme()
        } label: {
            HStack(spacing: 12) {
                Text("✨").font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Create your own").font(.headline)
                    Text("Your photo, colours and key shape").font(.caption).opacity(0.9)
                }
                Spacer()
                if !settings.plus {
                    Text("Plus").font(.caption2.bold()).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(.white.opacity(0.25)))
                }
            }
            .foregroundStyle(.white)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.36, green: 0.16, blue: 0.53), Color(red: 0.77, green: 0.33, blue: 0.42),
                                              Color(red: 0.96, green: 0.64, blue: 0.38)], startPoint: .leading, endPoint: .trailing)))
        }
        .buttonStyle(.plain)
    }

    private func seeAll(_ id: String) -> some View {
        Button { withAnimation(.snappy) { tab = id } } label: {
            Text("See all").font(.footnote.weight(.semibold))
        }
    }

    private func shelf(title: String, count: Int, ids: [String], trailing: AnyView) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(title).font(.title3.bold())
                Text("\(count)").font(.footnote).foregroundStyle(.secondary)
                Spacer()
                trailing
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(ids, id: \.self) { id in tile(id).frame(width: 118) }
                }
                .padding(.horizontal, 16).padding(.vertical, 3)
            }
            .padding(.horizontal, -16)
        }
    }

    private func grid(_ ids: [String], header: AnyView) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 14) {
                ForEach(ids, id: \.self) { tile($0) }
            }
        }
    }

    private func tile(_ id: String) -> some View {
        ThemeTile(id: id, settings: settings) {
            if ThemeID.isLocked(id, settings), let pack = Premium.pack(ofTheme: String(id.dropFirst(2))) {
                buy = .pack(pack.id, preview: id)
            } else {
                withAnimation(.snappy) { ThemeID.select(id, &settings) }
            }
        } onEdit: {
            editing = ThemeID.custom(id, settings)
        }
    }
}

/// One theme: its picture, a tick when in use, a lock when not bought.
struct ThemeTile: View {
    let id: String
    let settings: KeyboardSettings
    let onTap: () -> Void
    var onEdit: () -> Void = {}

    var body: some View {
        let selected = ThemeID.current(settings) == id
        VStack(spacing: 5) {
            Button(action: onTap) {
                ThemeThumb(id: id, settings: settings)
                    .overlay(alignment: .topTrailing) {
                        if ThemeID.isLocked(id, settings) {
                            Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                .padding(5).background(Circle().fill(.black.opacity(0.55))).padding(5)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if selected {
                            Label("Selected", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(.ultraThinMaterial, in: Capsule())
                                .padding(.bottom, 4)
                        }
                    }
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(selected ? Color.accentColor : .clear, lineWidth: 3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(ThemeID.name(id, settings))
            .accessibilityAddTraits(selected ? .isSelected : [])
            HStack(spacing: 4) {
                Text(ThemeID.name(id, settings)).font(.caption.weight(.medium)).lineLimit(1)
                if id.hasPrefix("c:") {
                    Button(action: onEdit) { Image(systemName: "pencil.circle.fill") }
                        .buttonStyle(.borderless).font(.caption)
                }
            }
        }
    }
}

/// A theme's miniature keyboard ("Automatic" shows dark and light together).
struct ThemeThumb: View {
    let id: String
    let settings: KeyboardSettings
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if id == KeyboardTheme.system.rawValue {
            ZStack(alignment: .bottomTrailing) {
                KeyboardThumbnail(theme: .system, scheme: .dark).padding(.trailing, 16).padding(.bottom, 14)
                KeyboardThumbnail(theme: .system, scheme: .light).padding(.leading, 16).padding(.top, 14)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
            }
        } else {
            let p = ThemeID.palette(id, settings, scheme: scheme)
            KeyboardThumbnail(palette: p, scheme: scheme, picture: ThumbImages.image(for: p))
        }
    }
}

private struct PriceChip: View {
    let text: String
    var body: some View {
        Text(text).font(.caption.bold())
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
            .foregroundStyle(Color.accentColor)
    }
}

private struct PlusBar: View {
    let price: String
    var body: some View {
        let gold = Color(red: 0.83, green: 0.69, blue: 0.22)
        HStack(spacing: 8) {
            Text("Arqam Plus").font(.subheadline.bold()).foregroundStyle(gold)
            Text("\(Premium.themeCount) \(loc("themes")) · \(loc("sounds")) · \(loc("fonts")) · \(loc("theme maker"))")
                .font(.caption).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
            Spacer(minLength: 4)
            Text(price).font(.subheadline.bold()).foregroundStyle(gold)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.11), Color(red: 0.23, green: 0.18, blue: 0.07)],
                                 startPoint: .leading, endPoint: .trailing)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(gold.opacity(0.5)))
    }
}

/// A pack's name, what is in it, and its price (or "Owned").
private struct PackBanner: View {
    let pack: StorePack
    let settings: KeyboardSettings
    let onBuy: () -> Void
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(spacing: 10) {
            Text(pack.icon).font(.largeTitle)
            VStack(alignment: .leading, spacing: 2) {
                Text(loc(pack.name)).font(.title3.bold())
                Text(loc(pack.sub)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if Premium.owns(pack.id, settings) {
                PriceChip(text: "✓ " + loc("Owned"))
            } else {
                Button(store.price(pack.id, fallback: pack.price), action: onBuy)
                    .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).font(.footnote.bold())
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
    }
}

// MARK: - Buying

/// "Make Arqam yours": the pack, or Arqam Plus for everything. One-time purchases through Apple.
struct BuySheet: View {
    let focus: BuyFocus
    @Binding var settings: KeyboardSettings
    var onDone: (Bool) -> Void = { _ in }
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("betaUnlockAll") private var betaUnlock = false
    var makerPreview: AnyView? = nil

    private var pack: StorePack? {
        if case .pack(let id, _) = focus {
            return Premium.themePacks.first { $0.id == id } ?? [Premium.soundPack, Premium.fontPack].first { $0.id == id }
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    preview
                    if let pack { packOption(pack) }
                    plusOption
                    Text("One payment through Apple. No subscription. Works on all your devices.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button("Restore purchases") { Task { await store.restore() } }.font(.subheadline)
                    if store.isBeta {
                        Toggle(isOn: $betaUnlock) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Unlock everything for testing")
                                Text("TestFlight only: free for beta testers, never in the App Store.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
                        .onChange(of: betaUnlock) { _, on in if on { finish(true) } }
                    }
                    if store.busy { ProgressView() }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Make Arqam yours")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { SwiftUI.ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .alert(store.message ?? "", isPresented: showingMessage) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private var showingMessage: Binding<Bool> {
        Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })
    }

    private func packOption(_ pack: StorePack) -> some View {
        let price = store.price(pack.id, fallback: pack.price)
        return option(title: loc(pack.name), detail: packDetail(pack), price: price, best: false) { purchase(pack.id) }
    }

    private var plusOption: some View {
        let detail = String(Premium.themeCount) + " " + loc("themes") + ", "
            + loc("the theme maker, all key sounds and fonts, and future packs")
        return option(title: "Arqam Plus", detail: detail, price: store.plusPrice, best: true) { purchase(Premium.plusID) }
    }

    private var subtitle: String {
        switch focus {
        case .maker: return loc("Saving your own themes is part of Arqam Plus.")
        case .plus: return loc("Every pack and the theme maker, paid once.")
        case .pack: return loc("Unlock this pack, or get everything with Arqam Plus.")
        }
    }

    @ViewBuilder private var preview: some View {
        switch focus {
        case .pack(let id, let previewID):
            if let previewID, !previewID.isEmpty {
                ThemeThumb(id: previewID, settings: settings).frame(maxWidth: 300)
            } else {
                Image(systemName: id == Premium.soundPack.id ? "speaker.wave.2.fill" : "textformat")
                    .font(.system(size: 54, weight: .semibold)).foregroundStyle(Color(red: 0.83, green: 0.69, blue: 0.22))
                    .frame(maxWidth: .infinity, minHeight: 110)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(white: 0.12)))
            }
        case .plus:
            ThemeThumb(id: "p:goldstar", settings: settings).frame(maxWidth: 300)
        case .maker:
            makerPreview
        }
    }

    private func packDetail(_ pack: StorePack) -> String {
        if pack.id == Premium.soundPack.id { return KeySounds.all.filter { !$0.isFree }.map { loc($0.name) }.joined(separator: ", ") }
        if pack.id == Premium.fontPack.id { return KeyFonts.all.filter { !$0.isFree }.map { loc($0.name) }.joined(separator: ", ") }
        return "\(pack.themes.count) \(loc("themes")): " + pack.themes.compactMap { Premium.themes[$0].map { loc($0.name) } }.joined(separator: ", ")
    }

    private func option(title: String, detail: String, price: String, best: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).font(.headline)
                    if best {
                        Text("Once, forever").font(.caption2.bold()).foregroundStyle(.white)
                            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(Color.accentColor))
                    }
                    Spacer()
                    Text(price).font(.headline).foregroundStyle(Color.accentColor)
                }
                Text(detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(best ? Color.accentColor : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(store.busy)
    }

    private func purchase(_ id: String) {
        Task {
            if await store.buy(id) { finish(true) }
        }
    }

    private func finish(_ unlocked: Bool) {
        onDone(unlocked)
        dismiss()
    }
}

// MARK: - Miniature keyboard

/// A miniature keyboard drawn in a theme's colours: top bar, letter rows and bottom row.
struct KeyboardThumbnail: View {
    let palette: Palette
    let scheme: ColorScheme
    var picture: UIImage? = nil
    /// Extra blur on the picture (theme maker preview).
    var blur: CGFloat = 0

    init(theme: KeyboardTheme, scheme: ColorScheme) {
        self.palette = Palette.make(theme, system: scheme)
        self.scheme = scheme
    }

    init(palette: Palette, scheme: ColorScheme, picture: UIImage? = nil, blur: CGFloat = 0) {
        self.palette = palette
        self.scheme = scheme
        self.picture = picture
        self.blur = blur
    }

    private static let rows = ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]

    var body: some View {
        let p = palette
        let textScheme = p.scheme ?? scheme
        let background = p.background ?? (scheme == .dark
            ? Color(red: 0.17, green: 0.17, blue: 0.18)
            : Color(red: 0.82, green: 0.83, blue: 0.86))
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule().fill((p.text ?? Color.primary).opacity(0.3)).frame(width: 16, height: 6)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 12)
            .background(p.bar ?? .clear)
            .padding(.horizontal, -5).padding(.top, -5)
            ForEach(Array(Self.rows.enumerated()), id: \.offset) { r, row in
                HStack(spacing: 2) {
                    if r == 2 { key(p.special, "").frame(width: 13) }
                    ForEach(Array(row), id: \.self) { ch in key(p.key, String(ch)) }
                    if r == 2 { key(p.special, "").frame(width: 13) }
                }
                .padding(.horizontal, r == 1 ? 6 : 0)
            }
            HStack(spacing: 2) {
                key(p.special, "").frame(width: 18)
                key(p.key, "")
                key(p.accent, "").frame(width: 18)
            }
        }
        .padding(5)
        .background {
            ZStack {
                background
                if let picture {
                    GeometryReader { g in
                        Image(uiImage: picture).resizable().scaledToFill()
                            .frame(width: g.size.width, height: g.size.height).clipped()
                            .blur(radius: blur)
                    }
                    if p.dim > 0 { Color.black.opacity(p.dim) }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .environment(\.colorScheme, textScheme)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func key(_ fill: Color, _ letter: String) -> some View {
        let radius: CGFloat = palette.shape == .square ? 1 : palette.shape == .pill ? 7.5 : 2.5
        let ink = palette.text ?? Color.primary
        return RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(fill)
            .overlay {
                if palette.border {
                    RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(ink.opacity(0.35), lineWidth: 0.5)
                }
            }
            .overlay(Text(letter).font(.system(size: 6.5, weight: .medium)).foregroundStyle(ink))
            .frame(maxWidth: .infinity)
            .frame(height: 15)
    }
}
