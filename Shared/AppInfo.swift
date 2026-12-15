import Foundation

enum AppInfo {
    /// Public privacy-policy page (App Store Connect needs one for keyboards).
    /// docs/privacy-policy.html, served by GitHub Pages from the public repo eamalhajri/arqam-privacy.
    static let privacyPolicyURL = URL(string: "https://eamalhajri.github.io/arqam-privacy/")!
}

/// Lets the app show whether the keyboard has Full Access.
/// The keyboard can only write to the shared App Group when Full Access is on, so a
/// recent timestamp written by the keyboard means "on".
enum FullAccessStatus {
    private static let key = "fullAccessConfirmedAt"
    private static var group: UserDefaults? { UserDefaults(suiteName: SettingsStore.appGroupID) }

    /// Called by the keyboard each time it appears with Full Access.
    static func confirm() { group?.set(Date(), forKey: key) }

    /// Called by the keyboard when it appears without Full Access.
    static func clear() { group?.removeObject(forKey: key) }

    /// Last time the keyboard reported Full Access, if ever.
    static var lastConfirmed: Date? { group?.object(forKey: key) as? Date }
}
