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

    /// Screens shown on their own (home and type use the normal home screen).
    static var standalone: String? {
        guard let name, name != "home", name != "type" else { return nil }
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
        case "themes": NavigationStack { ThemesView(settings: $settings) }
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
        let preview = Premium.themePacks.first { $0.id == id }?.themes.first
        BuySheet(focus: .pack(id, preview: preview), settings: $settings)
    }
}
