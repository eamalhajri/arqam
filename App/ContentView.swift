import SwiftUI
import UIKit

struct ContentView: View {
    @State private var settings = SettingsStore.load()
    @State private var testText = ""
    @FocusState private var typing: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @StateObject private var store = Store.shared
    @AppStorage("betaUnlockAll") private var betaUnlock = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    SetupCard()

                    // Main areas as cards, like SwiftKey's hub: a glance tells what each one is.
                    LazyVGrid(columns: columns, spacing: 12) {
                        NavigationLink { LanguagesView(settings: $settings) } label: {
                            HubCard(icon: "character.bubble", tint: .indigo, title: loc("Languages"),
                                    subtitle: loc("Set the languages for your keyboard")) {
                                LanguageArt(codes: settings.enabledLanguages.map(\.code))
                            }
                        }
                        NavigationLink { ThemesView(settings: $settings) } label: {
                            HubCard(icon: "paintpalette.fill", tint: .pink, title: loc("Themes"),
                                    subtitle: loc("Change the look of your keys")) {
                                ThemeThumb(id: ThemeID.current(settings), settings: settings)
                                    .frame(width: 112)
                            }
                        }
                        NavigationLink { NumberTypesView(settings: $settings) } label: {
                            HubCard(icon: "textformat.123", tint: .orange, title: loc("Numbers"),
                                    subtitle: loc("The always-on row of digits and its types")) {
                                NumberArt(samples: settings.enabledLanguages.map { settings.rowSystem(for: $0).keyLabel })
                            }
                        }
                        NavigationLink { TypingView(settings: $settings) } label: {
                            HubCard(icon: "hand.tap.fill", tint: .teal, title: loc("Typing"),
                                    subtitle: loc("Key size, pop-up and vibration")) {
                                SymbolArt(name: "keyboard", tint: .teal)
                            }
                        }
                        NavigationLink { KeySoundsView(settings: $settings) } label: {
                            HubCard(icon: "speaker.wave.2.fill", tint: .orange, title: loc("Key sounds"),
                                    subtitle: loc("Mechanical, typewriter, bubble and more")) {
                                SymbolArt(name: "waveform", tint: .orange)
                            }
                        }
                        NavigationLink { KeyFontsView(settings: $settings) } label: {
                            HubCard(icon: "textformat", tint: .gray, title: loc("Key fonts"),
                                    subtitle: loc("Kufi, Naskh, Ruqaa and modern fonts")) {
                                Text("أ Aa").font(.system(size: 26, weight: .bold, design: .serif)).foregroundStyle(Color.accentColor)
                            }
                        }
                        NavigationLink { ToolbarItemsView(settings: $settings) } label: {
                            HubCard(icon: "menubar.rectangle", tint: .blue, title: loc("Top bar"),
                                    subtitle: loc("Shortcuts above the keys")) {
                                ToolbarArt(icons: settings.toolbarItems.map(\.icon))
                            }
                        }
                        NavigationLink { SuggestionsView(settings: $settings) } label: {
                            HubCard(icon: "text.bubble.fill", tint: .green, title: loc("Suggestions"),
                                    subtitle: loc("Word suggestions as you type")) {
                                WordsArt()
                            }
                        }
                        NavigationLink { ClipboardSettingsView(settings: $settings) } label: {
                            HubCard(icon: "doc.on.clipboard.fill", tint: .purple, title: loc("Clipboard"),
                                    subtitle: loc("Paste recent text, pin what you need")) {
                                SymbolArt(name: "pin.fill", tint: .purple)
                            }
                        }
                        NavigationLink { PrivacyView() } label: {
                            HubCard(icon: "lock.shield.fill", tint: .gray, title: loc("Privacy"),
                                    subtitle: loc("No data collected, no internet")) {
                                SymbolArt(name: "checkmark.shield", tint: .gray)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    // Try it
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Try your keyboard").font(.headline)
                        TextField("Tap here and switch to Arqam with 🌐", text: $testText, axis: .vertical)
                            .lineLimit(3...6)
                            .focused($typing)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(.secondarySystemGroupedBackground)))
                    }
                }
                .padding(16)
            }
            // Tapping outside the text box, or scrolling, puts the keyboard away.
            // Taps inside the box (cursor, double-tap to select) keep it up.
            .scrollDismissesKeyboard(.interactively)
            .dismissKeyboardOnTapOutside()
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Arqam")
        }
        .environmentObject(store)
        .task { store.start() }
        .onChange(of: store.purchased) { _, _ in applyPurchases() }
        .onChange(of: store.ready) { _, _ in applyPurchases() }
        .onChange(of: store.isBeta) { _, _ in applyPurchases() }
        .onChange(of: betaUnlock) { _, _ in applyPurchases() }
        .onChange(of: settings) { oldValue, newValue in
            var s = newValue
            if oldValue.numeralOrder != newValue.numeralOrder || oldValue.matchLanguage != newValue.matchLanguage {
                s.keyboardPick = nil
            }
            SettingsStore.save(s)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { settings = SettingsStore.load(); applyPurchases() }
        }
    }

    /// Copies what the user owns (from the App Store) into the settings the keyboard reads.
    private func applyPurchases() {
        guard store.ready else { return }
        let owned = store.purchased.subtracting([Premium.plusID]).sorted()
        let plus = store.purchased.contains(Premium.plusID) || (store.isBeta && betaUnlock)
        if settings.ownedPacks != owned { settings.ownedPacks = owned }
        if settings.plus != plus { settings.plus = plus }
    }
}

// MARK: - Detail screens

/// Key size, pop-up effect and vibration (sounds have their own card).
struct TypingView: View {
    @Binding var settings: KeyboardSettings
    var body: some View {
        Form {
            Section {
                Toggle("Automatic height", isOn: $settings.autoKeyboardHeight)
                Picker("Keyboard height", selection: $settings.keyboardSize) {
                    ForEach(KeyboardSize.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(settings.autoKeyboardHeight)
            } header: {
                Text("Keyboard height")
            } footer: {
                Text("Automatic fits the keys to your iPhone's screen; turn it off to choose Smaller, Normal or Larger.")
            }
            Section {
                Picker("Key press effect", selection: $settings.keyPressEffect) {
                    ForEach(KeyPressEffect.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Vibrate on key press", isOn: $settings.keyVibration)
            } footer: {
                Text("Vibration needs Full Access. Key sounds are in the Key sounds card.")
            }
            Section {
                Stepper(value: $settings.emojiRows, in: 3...7) {
                    HStack {
                        Text("Emoji rows")
                        Spacer()
                        Text("\(settings.emojiRows)").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                EmojiRowsPreview(rows: settings.emojiRows)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            } footer: {
                Text("How many rows of emoji the emoji panel shows. More rows make the emoji smaller.")
            }
        }
        .navigationTitle("Typing")
    }
}

/// The emoji panel at the chosen number of rows, the same height as on the keyboard. Swipe
/// sideways and tap emoji to try it.
private struct EmojiRowsPreview: View {
    let rows: Int
    @State private var typed = ""
    private static let emoji = Array("😀😃😄😁😆😅🤣😂🙂🙃🫠😉😊😇🥰😍🤩😘😗☺️😚😙🥲😋😛😜🤪😝🤑🤗🤭🫢🫣🤫🤔🫡🤐🤨😐😑😶🫥😏😒🙄😬🤥😌😔😪🤤😴😷🤒🤕🤢🤮🤧🥵🥶🥴😵🤯🤠🥳🥸😎🤓🧐😕🫤😟🙁☹️😮😯😲😳🥺🥹😦😧😨😰😥😢😭😱😖😣😞😓😩😫🥱😤😡😠🤬❤️🧡💛💚💙💜🖤🤍🤎💔👍👎👏🙌🤝🙏💪🎉✨🔥⭐️🌙☀️🌹🌸☕️🍵🎁").map(String.init)

    var body: some View {
        let height: CGFloat = 200
        let cell = max(24, (height / CGFloat(rows)).rounded(.down))
        VStack(spacing: 6) {
            Text(typed.isEmpty ? loc("Tap emoji to try") : typed)
                .font(.callout).lineLimit(1).truncationMode(.head)
                .foregroundStyle(typed.isEmpty ? Color.white.opacity(0.45) : .white)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .padding(.horizontal, 10)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.black))
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: Array(repeating: GridItem(.fixed(cell), spacing: 0), count: rows), spacing: 0) {
                    ForEach(Array(Self.emoji.enumerated()), id: \.offset) { _, e in
                        Button { typed = String((typed + e).suffix(24)) } label: {
                            Text(e).font(.system(size: cell * 0.72)).frame(width: cell + 2, height: cell)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(height: cell * CGFloat(rows))
            .animation(.snappy, value: rows)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(white: 0.17)))
        .environment(\.colorScheme, .dark)
    }
}

/// Word suggestions and the typing history.
struct SuggestionsView: View {
    @Binding var settings: KeyboardSettings
    @State private var confirmClear = false
    var body: some View {
        Form {
            Section {
                Toggle("Word suggestions", isOn: $settings.suggestionsOn)
                Toggle("Learn from my typing", isOn: $settings.learnWords)
                    .disabled(!settings.suggestionsOn)
                Button("Clear typing history", role: .destructive) { confirmClear = true }
            } footer: {
                Text("The bar at the top shows shortcuts at the start of an empty line, then the three most likely words as you type: from what you type most, then each language's most common words. Arqam learns only on this iPhone, and never in password, email, web address or number fields.")
            }
        }
        .navigationTitle("Suggestions")
        .confirmationDialog("Clear everything Arqam has learned from your typing?",
                            isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear typing history", role: .destructive) { settings.historyClearedAt = Date() }
        }
    }
}

/// Clipboard on/off and saved clips, with the simple fixed rule for recent clips.
struct ClipboardSettingsView: View {
    @Binding var settings: KeyboardSettings
    var body: some View {
        Form {
            Section {
                Toggle("Clipboard", isOn: $settings.clipboardOn)
                NavigationLink("Saved clips") { ClipboardView(retention: settings.clipRetention) }
            }
            Section {
                TipRow(symbol: "doc.on.clipboard", bold: "Copy", text: "any text, and Paste appears in the top bar of the keyboard.")
                TipRow(symbol: "pin.fill", bold: "Pin", text: "a clip to keep it until you delete it (up to 50).")
            } footer: {
                Text("Clips stay on this iPhone only. Even when full, the clipboard takes less space than one photo.")
            }
        }
        .navigationTitle("Clipboard")
    }
}

/// An icon, a bold word and the rest of the sentence.
struct TipRow: View {
    let symbol: String
    let bold: LocalizedStringKey
    let text: LocalizedStringKey
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.accentColor)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.accentColor.opacity(0.14)))
            (Text(bold).bold() + Text(" ") + Text(text)).font(.subheadline)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Home pieces

/// "Turn the keyboard on" until Full Access has been seen; then a small status line.
struct SetupCard: View {
    var body: some View {
        let ready = FullAccessStatus.lastConfirmed != nil
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: ready ? "checkmark.circle.fill" : "keyboard.badge.ellipsis")
                    .font(.title2).foregroundStyle(ready ? .green : .orange)
                Text(ready ? loc("Arqam is on") : loc("Turn the keyboard on")).font(.headline)
                Spacer()
                NavigationLink { FullAccessView() } label: {
                    Text(ready ? loc("Full Access: On") : loc("Full Access")).font(.subheadline)
                }
            }
            if !ready {
                Text("Settings › General › Keyboard › Keyboards › Add New Keyboard… › Arqam")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } label: {
                    Text("Open Settings").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
    }
}

/// One card on the home screen: icon, title, one line about it, and a small picture.
struct HubCard<Art: View>: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String
    @ViewBuilder var art: Art

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.gradient))
                Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
            }
            Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            HStack { Spacer(minLength: 0); art }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 178, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.primary.opacity(0.06)))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct LanguageArt: View {
    let codes: [String]
    var body: some View {
        HStack(spacing: -8) {
            ForEach(Array(codes.prefix(3).enumerated()), id: \.offset) { i, code in
                Text(code).font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 44, height: 34)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill([Color.indigo, .blue, .teal][i % 3].gradient))
                    .rotationEffect(.degrees(Double(i * 6 - 4)))
            }
        }
    }
}

private struct NumberArt: View {
    let samples: [String]
    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            ForEach(Array(Array(Set(samples)).sorted().prefix(2).enumerated()), id: \.offset) { _, s in
                Text(s).font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [.orange, .pink], startPoint: .leading, endPoint: .trailing))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct ToolbarArt: View {
    let icons: [String]
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(icons.prefix(4).enumerated()), id: \.offset) { _, icon in
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 22)
                    .background(Capsule().fill(Color.blue.opacity(0.15)))
                    .foregroundStyle(.blue)
            }
        }
    }
}

private struct WordsArt: View {
    var body: some View {
        HStack(spacing: 4) {
            ForEach(["the", "this", "that"], id: \.self) { w in
                Text(w).font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(Capsule().fill(Color.green.opacity(w == "this" ? 0.3 : 0.12)))
            }
        }
    }
}

private struct SymbolArt: View {
    let name: String
    let tint: Color
    var body: some View {
        Image(systemName: name).font(.system(size: 34, weight: .medium))
            .foregroundStyle(tint.gradient)
            .frame(height: 40)
    }
}

/// Turn languages on/off and drag them into swipe order.
struct LanguagesView: View {
    @Binding var settings: KeyboardSettings

    private var available: [KeyboardLanguage] {
        KeyboardLanguage.allCases.filter { !settings.enabledLanguages.contains($0) }
    }

    var body: some View {
        List {
            Section {
                ForEach(settings.enabledLanguages) { lang in
                    languageRow(lang)
                }
                .onMove { from, to in settings.enabledLanguages.move(fromOffsets: from, toOffset: to) }
                .onDelete { offsets in
                    guard settings.enabledLanguages.count - offsets.count >= 1 else { return }
                    settings.enabledLanguages.remove(atOffsets: offsets)
                    if !settings.enabledLanguages.contains(settings.currentLanguage) {
                        settings.currentLanguage = settings.enabledLanguages[0]
                    }
                }
            } header: {
                Text("On the keyboard")
            } footer: {
                Text("Swipe the space bar to move between these, in this order. Drag ≡ to reorder.")
            }

            if !available.isEmpty {
                Section("More languages") {
                    ForEach(available) { lang in
                        Button {
                            settings.enabledLanguages.append(lang)
                        } label: {
                            HStack {
                                Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                                languageRow(lang)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Languages")
    }

    private func languageRow(_ lang: KeyboardLanguage) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(lang.displayName)
            Text("\(lang.code) · " + lang.rows[0].prefix(6).joined(separator: " ") + " · digits " + lang.nativeNumerals.keyLabel)
                .font(.caption).foregroundStyle(.secondary)
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}

/// Saved clips and recent copies, managed from the app.
struct ClipboardView: View {
    let retention: ClipRetention
    @State private var items: [ClipItem] = []
    @State private var newText = ""

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Type a clip to save (address, phone…)", text: $newText, axis: .vertical)
                    Button("Save") {
                        items = ClipboardStore.add(newText, pinned: true, retention: retention)
                        newText = ""
                    }
                    .disabled(newText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                // PasteButton reads the clipboard without iOS's "Allow Paste" prompt.
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first else { return }
                    DispatchQueue.main.async {
                        items = ClipboardStore.add(text, pinned: true, retention: retention)
                    }
                }
            } header: {
                Text("Add")
            }

            listSection("Saved", items.filter(\.pinned))
            listSection("Recent", items.filter { !$0.pinned })
        }
        .navigationTitle("Clipboard")
        .onAppear { items = ClipboardStore.load(retention: retention) }
    }

    @ViewBuilder private func listSection(_ title: String, _ list: [ClipItem]) -> some View {
        if !list.isEmpty {
            Section(title) {
                ForEach(list) { item in
                    HStack {
                        Text(item.text).lineLimit(3)
                        Spacer()
                        Button {
                            items = ClipboardStore.setPinned(item.id, !item.pinned, retention: retention)
                        } label: {
                            Image(systemName: item.pinned ? "pin.fill" : "pin")
                        }
                        .buttonStyle(.borderless)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            items = ClipboardStore.delete(item.id, retention: retention)
                        } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
        }
    }
}

/// Turn number types on/off and drag them into order.
struct NumberTypesView: View {
    @Binding var settings: KeyboardSettings

    private var available: [NumeralSystem] {
        NumeralSystem.allCases.filter { !settings.numeralOrder.contains($0) }
    }

    @State private var shownLanguage: KeyboardLanguage?

    var body: some View {
        List {
            Section {
                NumberRowPicture(settings: settings, language: $shownLanguage)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                HStack(spacing: 6) {
                    NumberTip(symbol: "hand.tap.fill", text: "Tap a number to type it")
                    NumberTip(symbol: "hand.point.up.left.fill", text: "Hold for other styles")
                    NumberTip(symbol: "textformat.123", text: "Top bar: change all numbers")
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
                .listRowBackground(Color.clear)
            }
            Section {
                Toggle("Show number row", isOn: $settings.showNumberRow)
            }
            // Default digits: one type for every language, or each language its own.
            Section {
                Toggle("Match digits to language", isOn: $settings.matchLanguage)
                if settings.matchLanguage {
                    ForEach(settings.enabledLanguages) { lang in
                        Picker(lang.displayName, selection: languageBinding(lang)) {
                            ForEach(settings.numeralOrder) { system in
                                Text("\(system.displayName)  \(system.keyLabel)").tag(system)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }
            } header: {
                Text("Default digits")
            } footer: {
                Text(settings.matchLanguage
                     ? "Each language uses its own number style."
                     : "One number style for all languages.")
            }

            Section {
                ForEach(Array(settings.numeralOrder.enumerated()), id: \.element) { index, system in
                    row(system, badge: index == 0 && !settings.matchLanguage ? "Default" : nil)
                }
                .onMove { from, to in settings.numeralOrder.move(fromOffsets: from, toOffset: to) }
                .onDelete { offsets in
                    guard settings.numeralOrder.count - offsets.count >= 1 else { return }
                    settings.numeralOrder.remove(atOffsets: offsets)
                }
            } header: {
                Text("On the keyboard")
            } footer: {
                Text(settings.matchLanguage
                     ? "Hold a number to see these styles."
                     : "The first is on the keyboard. Hold a number to see the rest.")
            }

            if !available.isEmpty {
                Section("More number types") {
                    ForEach(available) { system in
                        Button {
                            settings.numeralOrder.append(system)
                        } label: {
                            HStack {
                                Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                                row(system, badge: nil)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Number types")
    }

    private func languageBinding(_ lang: KeyboardLanguage) -> Binding<NumeralSystem> {
        Binding(
            get: { settings.rowSystem(for: lang) },
            set: { settings.languageNumerals[lang.rawValue] = $0 }
        )
    }

    private func row(_ system: NumeralSystem, badge: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(system.displayName)
                if let badge {
                    Text(badge).font(.caption2.bold())
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                }
            }
            Text(system.sample).font(.callout.monospaced()).foregroundStyle(.secondary)
                .environment(\.layoutDirection, .leftToRight)
            Text(loc(system.usage)).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// A short tip under the number-row picture.
private struct NumberTip: View {
    let symbol: String
    let text: LocalizedStringKey
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.accentColor)
            Text(text).font(.caption2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8).padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
    }
}

/// The keyboard as it will look: the number row in blue above a language's letters, with the
/// long-press bubble. Follows every option on this page.
private struct NumberRowPicture: View {
    let settings: KeyboardSettings
    @Binding var language: KeyboardLanguage?

    var body: some View {
        let enabled = settings.enabledLanguages
        let lang = language.flatMap { enabled.contains($0) ? $0 : nil }
            ?? (enabled.contains(settings.currentLanguage) ? settings.currentLanguage : enabled.first ?? .english)
        let system = settings.rowSystem(for: lang)
        let digits = system.digits
        let alts = settings.variantSystems(for: lang).prefix(4).map { $0.digits[2] }
        VStack(spacing: 5) {
            if enabled.count > 1 {
                HStack(spacing: 6) {
                    ForEach(enabled) { l in
                        Button { language = l } label: {
                            Text(l.displayName).font(.caption.weight(.semibold))
                                .padding(.horizontal, 11).padding(.vertical, 5)
                                .background(Capsule().fill(l == lang ? Color.blue : Color(white: 0.24)))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .padding(.bottom, 2)
            }
            if settings.showNumberRow {
                HStack(spacing: 3) {
                    ForEach(Array(alts.enumerated()), id: \.offset) { i, d in
                        Text(d).font(.system(size: 16, weight: .medium))
                            .frame(width: 30, height: 30)
                            .background(RoundedRectangle(cornerRadius: 7).fill(i == 0 ? Color.blue : Color.black.opacity(0.06)))
                            .foregroundStyle(i == 0 ? Color.white : Color.black)
                    }
                }
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 10).fill(.white).shadow(color: .black.opacity(0.5), radius: 7, y: 3))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 30)
            }
            HStack(spacing: 4) {
                ForEach(Array(digits.enumerated()), id: \.offset) { i, d in
                    Text(d).font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity).frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 6).fill(
                            !settings.showNumberRow ? Color(white: 0.17) : i == 2 ? Color.white : Color.blue))
                        .foregroundStyle(!settings.showNumberRow ? Color(white: 0.35) : i == 2 ? Color.blue : Color.white)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            ForEach(Array(lang.rows.prefix(3).enumerated()), id: \.offset) { _, row in
                HStack(spacing: 4) {
                    ForEach(Array(row.prefix(10).enumerated()), id: \.offset) { _, c in
                        Text(c).font(.system(size: 15))
                            .frame(maxWidth: .infinity).frame(height: 30)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.23)))
                            .foregroundStyle(.white)
                    }
                }
                .environment(\.layoutDirection, lang.isRightToLeft ? .rightToLeft : .leftToRight)
            }
            Text(settings.showNumberRow ? "\(lang.displayName): \(system.displayName)" : loc("Number row is off"))
                .font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.85)).padding(.top, 2)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(white: 0.11)))
        .accessibilityElement(children: .combine)
    }
}

/// Turn top-bar icons on/off and drag them into order.
struct ToolbarItemsView: View {
    @Binding var settings: KeyboardSettings

    private var available: [ToolbarItem] {
        ToolbarItem.allCases.filter { !settings.toolbarItems.contains($0) }
    }

    var body: some View {
        List {
            Section {
                ForEach(settings.toolbarItems) { item in
                    Label(item.title, systemImage: item.icon)
                }
                .onMove { from, to in settings.toolbarItems.move(fromOffsets: from, toOffset: to) }
                .onDelete { settings.toolbarItems.remove(atOffsets: $0) }
            } header: {
                Text("On the bar")
            } footer: {
                Text("Shown at the start of an empty line, in this order. Drag ≡ to reorder.")
            }

            if !available.isEmpty {
                Section("More icons") {
                    ForEach(available) { item in
                        Button {
                            settings.toolbarItems.append(item)
                        } label: {
                            HStack {
                                Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                                Label(item.title, systemImage: item.icon)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Top bar icons")
    }
}
