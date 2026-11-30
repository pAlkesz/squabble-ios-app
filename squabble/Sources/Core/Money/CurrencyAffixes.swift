import Foundation

/// The currency symbol around a number as the locale writes it ("€" before, " Ft" after), for
/// showing an amount while it's typed, when there's no finished value to format.
nonisolated struct CurrencyAffixes: Equatable, Sendable {
    let prefix: String
    let suffix: String

    init(code: String, locale: Locale = .current) {
        let sample = Decimal(0).formatted(
            .currency(code: code).presentation(.narrow).precision(.fractionLength(0)).locale(locale).attributed
        )
        let integers = sample.runs.filter { $0.numberPart == .integer }
        guard let first = integers.first, let last = integers.last else {
            self.prefix = ""
            self.suffix = " " + code
            return
        }
        self.prefix = String(sample[sample.startIndex..<first.range.lowerBound].characters)
        self.suffix = String(sample[last.range.upperBound..<sample.endIndex].characters)
    }

    /// The symbol alone, wherever the locale puts it: "€", "Ft".
    var symbol: String { (prefix + suffix).trimmingCharacters(in: .whitespaces) }
}
