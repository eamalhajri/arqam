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
            if state.clipWaiting, state.settings.clipboardOn {
                // iOS's own Paste button: pastes what was just copied without the "Allow Paste?" question.
                Spacer(minLength: 0)
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first else { return }
                    DispatchQueue.main.async { perform(.pasteText(text)) }
                }
                .labelStyle(.titleAndIcon)
                .buttonBorderShape(.capsule)
                Spacer(minLength: 0)
                toolButton("xmark") { state.clipWaiting = false }
            } else if let clip = state.freshClip, state.settings.clipboardOn {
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
                hideButton()
            } else {
                // The icons the user chose in the app (Top bar icons), in their order.
                // Fixed-width icons in the middle; the apps button (while typing) at the far end,
                // balanced by an empty space at the start so the icons stay centred.
                // Hide keyboard isn't in the middle group: it always sits at the far right.
                let trailing: CGFloat = (showsWords ? 44 : 0) + (wantsHide ? 46 : 0)
                Spacer(minLength: 0)
                Color.clear.frame(width: trailing)
                HStack(spacing: 14) {
                ForEach(state.settings.toolbarItems.filter {
                    ($0 != .clipboard || state.settings.clipboardOn) && $0 != .hideKeyboard
                }) { item in
                    if item == .numberType {
                        // Shows the digits in use (١٢٣, 123, ۱۲۳…); opens the number types.
                        Button { open(item) } label: {
                            Text(state.rowSystem.keyLabel)
                                .font(.system(size: 14, weight: .semibold))
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .environment(\.layoutDirection, .leftToRight)
                                .modifier(ToolChip())
                        }
                        .buttonStyle(ToolPressStyle())
                        .accessibilityLabel(item.title)
                    } else {
                        Button { open(item) } label: {
                            Image(systemName: item.icon).font(.system(size: 17)).modifier(ToolChip())
                        }
                        .buttonStyle(ToolPressStyle())
                        .accessibilityLabel(item.title)
                    }
                }
                }
                Spacer(minLength: 0)
                // Opened from the apps button while typing: same button brings the words back.
                if showsWords {
                    appsButton(open: true)
                }
                hideButton()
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
    private var wantsHide: Bool { state.settings.toolbarItems.contains(.hideKeyboard) }

    /// Puts the keyboard away. Always the last thing on the right of the bar, also while typing.
    @ViewBuilder private func hideButton() -> some View {
        if wantsHide {
            Button { perform(.dismissKeyboard) } label: {
                Image(systemName: ToolbarItem.hideKeyboard.icon).font(.system(size: 17))
                    .frame(width: 46)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ToolPressStyle())
            .accessibilityLabel(ToolbarItem.hideKeyboard.title)
        }
    }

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
        case .numberPad:  perform(.openNumberPad)
        case .numberType: perform(.showPanel(.numberTypes))
        case .language:   perform(.showPanel(.languages))
        case .hideKeyboard: perform(.dismissKeyboard)
        case .settings:   perform(.showPanel(.settings))   // quick settings inside the keyboard; the 🙂 key's menu opens the app
        }
    }

    private func toolButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18))
                .frame(width: 52)
                .frame(maxHeight: .infinity)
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
                        DispatchQueue.main.async { perform(.pasteText(text)) }
                    }
                    .labelStyle(.titleAndIcon)
                    .buttonBorderShape(.capsule)
                    .padding(.vertical, 2)

                    section(loc("Saved"), state.clips.filter(\.pinned))
                    section(loc("Recent"), state.clips.filter { !$0.pinned })
                    if state.clips.isEmpty {
                        note(loc("Copy text in any app, then tap Paste: it's typed and kept here. Tap the pin to save a clip for later."))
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

/// A top-bar icon: a soft round chip with a gap around it; the whole bar height is tappable.
struct ToolChip: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(width: 40, height: 34)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
            .frame(width: 46)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
    }
}

/// Dims a top-bar icon while it's pressed, so a tap is visibly registered.
struct ToolPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.45 : 1)
    }
}

/// Top of the keyboard while searching emoji (like SwiftKey): the matching emoji on top,
/// then the search field with what's been typed. Tapping an emoji types it into the app.
struct EmojiSearchHeader: View {
    @ObservedObject var state: KeyboardState
    let m: KeyboardMetrics
    let perform: (KeyAction) -> Void

    var body: some View {
        let rowH = KeyboardLayout.topHeight(state, m) / 2
        VStack(spacing: 0) {
            // Results (or most used before anything is typed).
            let query = state.emojiQuery ?? ""
            let list = query.trimmingCharacters(in: .whitespaces).isEmpty ? state.mostUsedEmoji : state.emojiResults
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.offset) { _, e in
                        Button { perform(.insertEmoji(e)) } label: {
                            Text(e).font(.system(size: rowH * 0.62))
                                .frame(width: rowH + 4, height: rowH)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 6)
            }
            .overlay {
                if list.isEmpty && !query.isEmpty {
                    Text(loc("No emoji found")).font(.system(size: 14)).foregroundColor(.secondary)
                }
            }
            .frame(height: rowH)

            // Search field.
            HStack(spacing: 8) {
                Button { perform(.endEmojiSearch) } label: {
                    Image(systemName: "chevron.backward").font(.system(size: 17, weight: .semibold))
                        .frame(width: 36, height: rowH - 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(loc("Back"))

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    if query.isEmpty {
                        Rectangle().fill(Color.accentColor).frame(width: 2, height: 18)
                        Text(loc("Search emoji")).foregroundColor(.secondary)
                    } else {
                        Text(query).lineLimit(1).truncationMode(.head)
                        Rectangle().fill(Color.accentColor).frame(width: 2, height: 18)
                    }
                    Spacer(minLength: 0)
                    if !query.isEmpty {
                        Button {
                            state.emojiQuery = ""
                            state.emojiResults = []
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(loc("Clear"))
                    }
                }
                .font(.system(size: 16))
                .padding(.horizontal, 10)
                .frame(height: rowH - 10)
                .background(Capsule().fill(Color.primary.opacity(0.1)))
            }
            .padding(.horizontal, 8)
            .frame(height: rowH)
        }
        .foregroundColor(.primary)
    }
}
