import SwiftUI

/// Screenshot mode for the App Store pictures. It only exists in Debug builds running in the
/// iOS Simulator (the GitHub "Screenshots" workflow); TestFlight and App Store builds never have it.
///
/// Launch with `-shot <name>`: home, type, themes, numbers, languages, sounds, fonts,
/// buy-plus, buy-<pack id>.
enum ShotMode {
    static let name: String? = {
        #if DEBUG && targetEnvironment(simulator)
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-shot"), i + 1 < args.count { return args[i + 1] }
        #endif
        return nil
    }()

    /// Prices for the pictures: the simulator has no App Store to ask.
    static func price(_ pack: String) -> String? {
        guard name != nil else { return nil }
        switch pack {
        case Premium.plusID: return "$9.99"
        case "sport": return "$1.29"
        case "colours", "gradients", "sounds", "fonts": return "$0.79"
        default: return "$0.99"
        }
    }

    /// Text typed into the test box for the keyboard pictures.
    static var sampleText: String {
        let lang = Locale.preferredLanguages.first ?? "en"
        return lang.hasPrefix("ar") ? "موعدنا يوم ١٥ الساعة ٧:٣٠ ✨" : "See you on the 15th at 7:30 ✨"
    }

    /// Starts every picture from fresh settings, so nothing looks bought. The keyboard picture
    /// gets a gold theme, and Arabic letters when the app runs in Arabic.
    static func prepare() {
        guard let name else { return }
        var s = KeyboardSettings()
        if name == "type" {
            ThemeID.select("p:goldstar", &s)
            s.plus = true
            if (Locale.preferredLanguages.first ?? "").hasPrefix("ar") {
                s.enabledLanguages = [.arabic, .english]
                s.currentLanguage = .arabic
            }
        }
        SettingsStore.save(s)
    }

    /// Screens shown on their own (home and type use the normal home screen).
    static var standalone: String? {
        guard let name, name != "home" else { return nil }
        return name
    }
}

/// One screen of the app on its own, for a screenshot.
struct ShotRoot: View {
    let name: String
    @State private var settings = SettingsStore.load()
    @StateObject private var store = Store.shared

    var body: some View {
        content.environmentObject(store)
    }

    @ViewBuilder private var content: some View {
        switch name {
        case "themes": NavigationStack { ThemesView(settings: $settings).navigationBarTitleDisplayMode(.inline) }
        case "type": ShotTypeView()
        case "numbers": NavigationStack { NumberTypesView(settings: $settings) }
        case "languages": NavigationStack { LanguagesView(settings: $settings) }
        case "sounds": NavigationStack { KeySoundsView(settings: $settings) }
        case "fonts": NavigationStack { KeyFontsView(settings: $settings) }
        case "buy-plus": BuySheet(focus: .plus, settings: $settings)
        default: buyPack
        }
    }

    @ViewBuilder private var buyPack: some View {
        let id = String(name.dropFirst(4))
        let preview = Premium.themePacks.first { $0.id == id }?.themes.first.map { "p:" + $0 }
        BuySheet(focus: .pack(id, preview: preview), settings: $settings)
    }
}

/// A text box with the keyboard up, for the keyboard pictures.
struct ShotTypeView: View {
    @State private var text = ShotMode.sampleText
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                Text("Try your keyboard").font(.headline)
                TextField("", text: $text, axis: .vertical)
                    .lineLimit(3...6)
                    .focused($focused)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground)))
                Spacer()
            }
            .padding(16)
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Arqam")
        }
        .task {
            try? await Task.sleep(for: .seconds(1))
            focused = true
        }
    }
}
