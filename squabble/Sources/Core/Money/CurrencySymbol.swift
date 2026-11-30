import Foundation

/// How Squabble writes a currency next to an amount: its narrow symbol ("Ft", "€", "$"), as
/// banking apps do, always after the number and a no-break space ("12 €"), in every locale.
/// The squabble or the page says which currency it is.
nonisolated enum CurrencySymbol {
    /// The code when the currency has no symbol of its own ("CHF").
    static func narrow(for code: String, locale: Locale = .current) -> String {
        let sample = Decimal(0).formatted(
            .currency(code: code).presentation(.narrow).precision(.fractionLength(0)).locale(locale).attributed
        )
        let symbol = sample.runs
            .filter { $0.numberSymbol == .currency }
            .map { String(sample[$0.range].characters) }
            .joined()
            .trimmingCharacters(in: .whitespaces)
        return symbol.isEmpty ? code : symbol
    }

    /// What goes after the number: the no-break space and the symbol.
    static func suffix(for code: String, locale: Locale = .current) -> String {
        "\u{00A0}" + narrow(for: code, locale: locale)
    }
}
