import Foundation

/// The language the app's own text is in: one of its localizations, so a phone set to a language
/// the app doesn't have reads in English. Scanned receipts carry translations keyed by these codes.
nonisolated enum AppLanguage {
    static var current: String {
        Bundle.main.preferredLocalizations.first.map { String($0.prefix(2)) } ?? "en"
    }

    /// "Italian" for `it`, in the app's language.
    static func name(of code: String) -> String {
        Locale(identifier: current).localizedString(forLanguageCode: code) ?? code
    }
}
