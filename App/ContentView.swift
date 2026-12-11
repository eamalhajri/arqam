import SwiftUI
import UIKit

struct ContentView: View {
    @State private var settings = SettingsStore.load()
    @State private var testText = ""
    @State private var confirmClear = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            Form {
                Section("Turn the keyboard on") {
                    Text("Settings › General › Keyboard › Keyboards › Add New Keyboard… › Arqam")
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    NavigationLink {
                        FullAccessView()
                    } label: {
                        LabeledContent("Full Access", value: FullAccessStatus.lastConfirmed != nil ? loc("On") : loc("Not detected"))
                    }
                }

                Section {
                    NavigationLink {
                        LanguagesView(settings: $settings)
                    } label: {
                        LabeledContent("Languages",
                                       value: settings.enabledLanguages.map(\.code).joined(separator: " · "))
                    }
                } header: {
                    Text("Languages")
                } footer: {
                    Text("Swipe the space bar left or right to move between them, in this order.")
                }

                Section {
                    NavigationLink {
                        NumberTypesView(settings: $settings)
                    } label: {
                        LabeledContent("Number types",
                                       value: settings.matchLanguage
                                           ? loc("Match digits to language")
                                           : settings.numeralOrder.map(\.shortCode).joined(separator: " · "))
                    }
                    Toggle("Show number row", isOn: $settings.showNumberRow)
                } header: {
                    Text("Number row")
                } footer: {
                    Text(settings.matchLanguage
                         ? "Each language starts with its own digits. Long-press a digit for the other number types."
                         : "The first number type is always on the row, whatever the language. Long-press a digit for the others.")
                }

                Section {
                    NavigationLink {
                        ToolbarItemsView(settings: $settings)
                    } label: {
                        LabeledContent("Top bar icons", value: "\(settings.toolbarItems.count)")
                    }
                } header: {
                    Text("Top bar")
                } footer: {
                    Text("Choose which icons the top bar shows at the start of an empty line.")
                }

                Section {
                    Toggle("Automatic height", isOn: $settings.autoKeyboardHeight)
                    Picker("Keyboard height", selection: $settings.keyboardSize) {
                        ForEach(KeyboardSize.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(settings.autoKeyboardHeight)
                    Picker("Theme", selection: $settings.theme) {
                        ForEach(KeyboardTheme.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Key press effect", selection: $settings.keyPressEffect) {
                        ForEach(KeyPressEffect.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle("Sound on key press", isOn: $settings.keySound)
                    Toggle("Vibrate on key press", isOn: $settings.keyVibration)
                } header: {
                    Text("Look and feel")
                } footer: {
                    Text("Automatic height fits the keys to your iPhone's screen; turn it off to choose Smaller, Normal or Larger. Automatic theme follows light or dark mode. Sound and vibration need Full Access; the sound also follows the silent switch.")
                }

                Section {
                    Toggle("Word suggestions", isOn: $settings.suggestionsOn)
                    Toggle("Learn from my typing", isOn: $settings.learnWords)
                        .disabled(!settings.suggestionsOn)
                    Button("Clear typing history", role: .destructive) { confirmClear = true }
                } header: {
                    Text("Suggestions")
                } footer: {
                    Text("The bar at the top shows shortcuts at the start of an empty line, then the three most likely words as you type: from what you type most, then each language's most common words. Arqam learns only on this iPhone, and never in password, email, web address or number fields.")
                }

                Section {
                    Toggle("Clipboard", isOn: $settings.clipboardOn)
                    Picker("Keep copied items", selection: $settings.clipRetention) {
                        ForEach(ClipRetention.allCases) { Text($0.title).tag($0) }
                    }
                    .disabled(!settings.clipboardOn)
                    NavigationLink("Saved clips") { ClipboardView(retention: settings.clipRetention) }
                } header: {
                    Text("Clipboard")
                } footer: {
                    Text("Text you copy appears in the keyboard's clipboard. Pin a clip to save it for later; saved clips never expire.")
                }

                Section {
                    NavigationLink("Privacy") { PrivacyView() }
                } footer: {
                    Text("Arqam collects no data and never connects to the internet.")
                }

                Section("Preview") {
                    ForEach(settings.enabledLanguages) { lang in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(lang.code).bold().frame(width: 36, alignment: .leading)
                                Text(settings.rowSystem(for: lang).sample)
                                    .font(.title3.monospaced())
                            }
                            Text(loc("Long-press: ") + settings.variantSystems(for: lang).dropFirst()
                                    .map(\.displayName).joined(separator: ", "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .environment(\.layoutDirection, .leftToRight)
                    }
                }

                Section("Try it") {
                    TextField("Tap here and switch to Arqam with 🌐", text: $testText, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle("Arqam")
            .confirmationDialog("Clear everything Arqam has learned from your typing?",
                                isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear typing history", role: .destructive) { settings.historyClearedAt = Date() }
            }
        }
        .onChange(of: settings) { oldValue, newValue in
            var s = newValue
            if oldValue.numeralOrder != newValue.numeralOrder || oldValue.matchLanguage != newValue.matchLanguage {
                s.keyboardPick = nil
            }
            SettingsStore.save(s)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { settings = SettingsStore.load() }
        }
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

    var body: some View {
        List {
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
                     ? "Each language uses the digits you choose here. The types below are offered on long-press."
                     : "Off: the first type in the list below is used for every language. Turn on to choose digits for each language.")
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
                     ? "Long-press shows these in this order. Each language's own default comes first."
                     : "The first one is on the number row. Long-press a digit to get the others, in this order. Drag ≡ to reorder.")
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
        }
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
