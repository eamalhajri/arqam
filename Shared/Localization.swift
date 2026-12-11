import Foundation

/// Looks up a user-facing string in Localizable.xcstrings (English, Arabic, Spanish, French, German).
/// SwiftUI `Text("literal")` is localized automatically; use `loc` for strings built in code.
func loc(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}
