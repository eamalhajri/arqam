import SwiftUI

/// Emoji data bundled with the keyboard (emoji.json, Emoji 15.0 so every one shows on iOS 17+).
/// Source: unicode-emoji-json (MIT).
struct EmojiGroup: Decodable, Identifiable {
    let name: String
    let icon: String
    let emojis: [String]
    var id: String { name }

    /// Loaded the first time the emoji panel opens; freed on a memory warning.
    private static var cache: [EmojiGroup]?

    static var all: [EmojiGroup] {
        if let cache { return cache }
        guard let url = Bundle.main.url(forResource: "emoji", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let groups = try? JSONDecoder().decode([EmojiGroup].self, from: data) else { return [] }
        cache = groups
        return groups
    }

    static func purge() { cache = nil }
}

/// Emoji, swiped side to side like the iPhone and SwiftKey emoji keyboards.
/// "Most used" comes first; the category bar follows as you swipe and jumps when tapped.
struct EmojiPanel: View {
    @ObservedObject var state: KeyboardState
    let m: KeyboardMetrics
    let perform: (KeyAction) -> Void

    @State private var visible: String? = "most"
    private var groups: [EmojiGroup] { EmojiGroup.all }
    private var cell: CGFloat { m.keyHeight }

    private struct Section: Identifiable { let id: String; let title: String; let emojis: [String] }

    private var sections: [Section] {
        var list: [Section] = []
        let most = state.mostUsedEmoji
        if !most.isEmpty { list.append(Section(id: "most", title: loc("Most used"), emojis: most)) }
        list += groups.map { Section(id: $0.name, title: loc($0.name), emojis: $0.emojis) }
        return list
    }

    var body: some View {
        VStack(spacing: 0) {
            Text((sections.first { $0.id == visible } ?? sections.first)?.title.uppercased() ?? "")
                .font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 2)

            ScrollViewReader { proxy in
              GeometryReader { geo in
                let rows = max(3, Int(geo.size.height / cell))   // as many rows as fit
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(sections) { section in
                            LazyHGrid(rows: Array(repeating: GridItem(.fixed(cell), spacing: 0), count: rows), spacing: 0) {
                                ForEach(Array(section.emojis.enumerated()), id: \.offset) { _, e in
                                    Button {
                                        perform(.insert(e))
                                        state.noteEmoji(e)
                                    } label: {
                                        Text(e).font(.system(size: cell * 0.7)).frame(width: cell + 2, height: cell)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .id(section.id)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, 6)
                }
                .scrollPosition(id: $visible, anchor: .leading)
              }
              .frame(maxHeight: .infinity)

                // Bottom bar: ABC · categories · delete
                HStack(spacing: 0) {
                    Button { perform(.showPanel(.keys)) } label: {
                        Text(state.language.lettersLabel).font(.system(size: 15, weight: .semibold))
                            .frame(width: 48, height: 36)
                    }
                    HStack(spacing: 0) {
                        if !state.mostUsedEmoji.isEmpty { categoryButton("🕘", id: "most", proxy: proxy) }
                        ForEach(groups) { g in categoryButton(g.icon, id: g.name, proxy: proxy) }
                    }
                    .frame(maxWidth: .infinity)
                    Button { perform(.backspace) } label: {
                        Image(systemName: "delete.left").font(.system(size: 18)).frame(width: 48, height: 36)
                    }
                }
                .foregroundColor(.primary)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.06))
            }
        }
    }

    private func categoryButton(_ icon: String, id: String, proxy: ScrollViewProxy) -> some View {
        Button {
            visible = id
            proxy.scrollTo(id, anchor: .leading)
        } label: {
            Text(icon).font(.system(size: 18)).frame(maxWidth: .infinity, minHeight: 32)
                .background(RoundedRectangle(cornerRadius: 7).fill(visible == id ? Color.primary.opacity(0.14) : .clear))
        }
        .buttonStyle(.plain)
    }
}

/// Small in-keyboard panels opened from the emoji key's long-press menu.
struct QuickPanel: View {
    @ObservedObject var state: KeyboardState
    let panel: KeyboardPanel
    let perform: (KeyAction) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.system(size: 16, weight: .semibold))
                Spacer()
                Button("Done") { perform(.showPanel(.keys)) }.font(.system(size: 16, weight: .semibold))
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            ScrollView {
                VStack(spacing: 0) { content }
                    .background(RoundedRectangle(cornerRadius: 11).fill(Color.primary.opacity(0.07)))
                    .padding(.horizontal, 10).padding(.bottom, 10)
            }
        }
        .foregroundColor(.primary)
    }

    private var title: String {
        switch panel {
        case .numberTypes: return loc("Number type")
        case .languages:   return loc("Language")
        default:           return loc("Keyboard settings")
        }
    }

    @ViewBuilder private var content: some View {
        switch panel {
        case .numberTypes:
            ForEach(state.settings.numeralOrder) { system in
                rowButton(system.displayName, detail: system.keyLabel, checked: system == state.rowSystem) {
                    state.setRowSystem(system)
                }
            }
            note(loc("Turn on more number types, and set their order, in the Arqam app."))
        case .languages:
            ForEach(state.settings.enabledLanguages) { lang in
                rowButton(lang.displayName, detail: lang.code, checked: lang == state.language) {
                    state.selectLanguage(lang)
                }
            }
            note(loc("Tip: swipe the space bar left or right to change language. Turn on more languages and set their order in the Arqam app."))
        default:
            Toggle("Number row", isOn: Binding(get: { state.settings.showNumberRow },
                                               set: { _ in state.toggleNumberRow() }))
                .padding(.horizontal, 14).padding(.vertical, 6)
            Toggle("Match digits to language", isOn: Binding(get: { state.settings.matchLanguage },
                                                            set: { state.setMatchLanguage($0) }))
                .padding(.horizontal, 14).padding(.vertical, 6)
            Toggle("Long-press changes number row", isOn: Binding(get: { state.settings.longPressSwitchesRow },
                                                                 set: { state.setLongPressSwitchesRow($0) }))
                .padding(.horizontal, 14).padding(.vertical, 6)
            Toggle("Word suggestions", isOn: Binding(get: { state.settings.suggestionsOn },
                                                    set: { state.setSuggestionsOn($0) }))
                .padding(.horizontal, 14).padding(.vertical, 6)
            Toggle("Learn from my typing", isOn: Binding(get: { state.settings.learnWords },
                                                        set: { state.setLearnWords($0) }))
                .padding(.horizontal, 14).padding(.vertical, 6)
            Toggle("Clipboard", isOn: Binding(get: { state.settings.clipboardOn },
                                             set: { state.setClipboardOn($0) }))
                .padding(.horizontal, 14).padding(.vertical, 6)
            rowButton(loc("Clipboard"), detail: "\(state.clips.count)", checked: false) { perform(.showPanel(.clipboard)) }
            rowButton(loc("Number pad"), detail: "", checked: false) { perform(.openNumberPad) }
            rowButton(loc("Convert numbers"), detail: "", checked: false) { perform(.showPanel(.convert)) }
            rowButton(loc("Number type"), detail: state.rowSystem.keyLabel, checked: false) { perform(.showPanel(.numberTypes)) }
            rowButton(loc("Language"), detail: state.language.code, checked: false) { perform(.showPanel(.languages)) }
        }
    }

    private func rowButton(_ title: String, detail: String, checked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Text(detail).foregroundColor(.secondary).environment(\.layoutDirection, .leftToRight)
                Image(systemName: checked ? "checkmark" : "chevron.right")
                    .foregroundColor(checked ? .accentColor : .secondary)
                    .opacity(checked || panel == .settings ? 1 : 0)
            }
            .padding(.horizontal, 14).frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 10)
    }
}
