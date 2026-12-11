import SwiftUI

/// The top row of the keyboard.
/// * At the start of an empty line (empty field or after a line break): shortcut icons
///   (clipboard, emoji, number type, language, settings).
/// * Right after copying something: a chip to paste it.
/// * Once you type: three word suggestions (best in the middle), replacing the icons, with an
///   apps button at the right that brings the icons back until the next key is typed.
struct SuggestionBar: View {
    @ObservedObject var state: KeyboardState
    let m: KeyboardMetrics
    let perform: (KeyAction) -> Void

    var body: some View {
        HStack(spacing: 0) {
            if let clip = state.freshClip, state.settings.clipboardOn {
                Button { perform(.pasteClip(clip)) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.on.clipboard")
                        Text(clip.text.replacingOccurrences(of: "\n", with: " "))
                            .lineLimit(1).truncationMode(.tail)
                    }
                    .font(.system(size: 15))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Capsule().fill(Color.primary.opacity(0.1)))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                toolButton("xmark") { state.freshClip = nil }
            } else if showsWords && !state.toolsWhileTyping {
                // Best suggestion in the middle, like SwiftKey; the apps button at the right.
                let ordered = middleFirst(state.suggestions)
                ForEach(Array(ordered.enumerated()), id: \.offset) { i, word in
                    if i > 0 { Divider().frame(height: m.keyHeight * 0.45) }
                    Button { perform(.acceptSuggestion(word)) } label: {
                        Text(word)
                            .font(.system(size: m.fontSize * 0.75,
                                          weight: word == state.suggestions.first ? .semibold : .regular))
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Divider().frame(height: m.keyHeight * 0.45)
                appsButton(open: false)
            } else {
                // The icons the user chose in the app (Top bar icons), in their order.
                ForEach(state.settings.toolbarItems.filter { $0 != .clipboard || state.settings.clipboardOn }) { item in
                    toolButton(item.icon) { open(item) }
                        .accessibilityLabel(item.title)
                }
                // Opened from the apps button while typing: same button brings the words back.
                if showsWords {
                    Divider().frame(height: m.keyHeight * 0.45)
                    appsButton(open: true)
                }
            }
        }
        .foregroundColor(.primary)
        .padding(.horizontal, 6)
    }

    /// Words are shown when there is text on the line and suggestions are on.
    private var showsWords: Bool {
        state.settings.suggestionsOn && state.hasText && !state.suggestions.isEmpty
    }

    /// Square "apps" button: shows the icons while typing (open: false) or goes back to the words (open: true).
    private func appsButton(open: Bool) -> some View {
        Button { state.toolsWhileTyping.toggle() } label: {
            Image(systemName: open ? "square.grid.2x2.fill" : "square.grid.2x2")
                .font(.system(size: 18))
                .frame(width: 44)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(open ? loc("Show suggestions") : loc("Show icons"))
    }

    private func open(_ item: ToolbarItem) {
        switch item {
        case .clipboard:  perform(.showPanel(.clipboard))
        case .emoji:      perform(.showPanel(.emoji))
        case .convert:    perform(.showPanel(.convert))
        case .numberPad:  perform(.openNumberPad)
        case .numberType: perform(.showPanel(.numberTypes))
        case .language:   perform(.showPanel(.languages))
        case .settings:   perform(.showPanel(.settings))
        }
    }

    private func toolButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// [best, 2nd, 3rd] → [2nd, best, 3rd]
    private func middleFirst(_ s: [String]) -> [String] {
        guard s.count >= 2 else { return s }
        var out = [s[1], s[0]]
        if s.count > 2 { out.append(s[2]) }
        return out
    }
}

/// Recent copies and saved clips. Tap to paste; pin to keep forever.
struct ClipboardPanel: View {
    @ObservedObject var state: KeyboardState
    let perform: (KeyAction) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Clipboard").font(.system(size: 16, weight: .semibold))
                Spacer()
                if state.clips.contains(where: { !$0.pinned }) {
                    Button("Clear recent") { state.clearRecentClips() }.font(.system(size: 14))
                }
                Button("Done") { perform(.showPanel(.keys)) }.font(.system(size: 16, weight: .semibold))
                    .padding(.leading, 10)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    // Always works: the system Paste button hands over what you copied, even when
                    // iOS doesn't let the keyboard read the clipboard by itself.
                    PasteButton(payloadType: String.self) { strings in
                        guard let text = strings.first else { return }
                        DispatchQueue.main.async { state.addClip(text) }
                    }
                    .labelStyle(.titleAndIcon)
                    .buttonBorderShape(.capsule)
                    .padding(.vertical, 2)
                    if !state.hasFullAccess {
                        note(loc("To collect what you copy automatically, turn on Allow Full Access: Settings › General › Keyboard › Keyboards › Arqam. Until then, tap Paste above to add a copied item."))
                    }
                    section(loc("Saved"), state.clips.filter(\.pinned))
                    section(loc("Recent"), state.clips.filter { !$0.pinned })
                    if state.clips.isEmpty {
                        note(loc("Copy text in any app and it appears here (or tap Paste). Tap the pin to save a clip for later."))
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 10)
            }
        }
        .foregroundColor(.primary)
        .onAppear { state.reloadClips() }
    }

    @ViewBuilder private func section(_ title: String, _ items: [ClipItem]) -> some View {
        if !items.isEmpty {
            Text(title.uppercased()).font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary)
                .padding(.top, 4).padding(.leading, 4)
            ForEach(items) { item in
                HStack(alignment: .top, spacing: 8) {
                    Button { perform(.pasteClip(item)) } label: {
                        Text(item.text).font(.system(size: 15)).lineLimit(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button { state.togglePin(item) } label: {
                        Image(systemName: item.pinned ? "pin.fill" : "pin")
                            .foregroundColor(item.pinned ? .accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                    Button { state.deleteClip(item) } label: {
                        Image(systemName: "trash").foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.07)))
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundColor(.secondary).padding(.vertical, 6).padding(.horizontal, 4)
    }
}

/// Convert numbers: shows the selected text (or the number before the cursor)
/// in each number type; tapping one replaces it.
struct ConvertPanel: View {
    @ObservedObject var state: KeyboardState
    let perform: (KeyAction) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Convert numbers").font(.system(size: 16, weight: .semibold))
                Spacer()
                Button("Done") { perform(.showPanel(.keys)) }.font(.system(size: 16, weight: .semibold))
            }
            .padding(.horizontal, 14).padding(.vertical, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if let source = state.convertSource {
                        Text(source.fromSelection ? "Selected text" : "Number before the cursor")
                            .font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary).textCase(.uppercase)
                            .padding(.leading, 4)
                        Text(source.text).font(.system(size: 17)).lineLimit(2)
                            .padding(.horizontal, 4).padding(.bottom, 4)
                            .environment(\.layoutDirection, .leftToRight)
                        ForEach(targets(for: source.text)) { system in
                            Button { perform(.convert(to: system)) } label: {
                                HStack {
                                    Text(NumberConverter.convert(source.text, to: system))
                                        .font(.system(size: 18)).lineLimit(1)
                                        .environment(\.layoutDirection, .leftToRight)
                                    Spacer()
                                    Text(system.displayName).font(.footnote).foregroundColor(.secondary)
                                }
                                .padding(.horizontal, 12).frame(minHeight: 44)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.07)))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        Text("Select text that has numbers, or put the cursor right after a number, then open Convert again.")
                            .font(.footnote).foregroundColor(.secondary).padding(.horizontal, 4).padding(.top, 6)
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 10)
            }
        }
        .foregroundColor(.primary)
    }

    /// Western first, then the user's types; without the type the text is already in.
    private func targets(for text: String) -> [NumeralSystem] {
        let current = NumberConverter.sourceSystem(of: text)
        var list: [NumeralSystem] = [.western]
        for s in state.settings.numeralOrder where s.isPositional && !list.contains(s) { list.append(s) }
        return list.filter { $0 != current }
    }
}
