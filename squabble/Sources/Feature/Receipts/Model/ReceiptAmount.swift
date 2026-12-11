import Foundation

/// Reads an amount as a receipt prints it: "1 490", "1.490 Ft", "12,50", "-300", "4 470 B"
/// (a VAT letter after it). Which mark is the decimal one depends on the currency: forints
/// have none, so "1.490" is a thousand and more.
nonisolated enum ReceiptAmount {
    static func parse(_ text: String, fractionDigits: Int) -> Decimal? {
        let isNegative = text.contains("-") || text.contains("\u{2212}")
        let kept = text.filter { $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }
        guard kept.contains(where: \.isNumber) else { return nil }

        let separators = kept.filter { $0 == "." || $0 == "," }
        var digits = kept
        var decimals = ""
        if let last = kept.lastIndex(where: { $0 == "." || $0 == "," }) {
            let after = kept[kept.index(after: last)...]
            let mixed = Set(separators).count > 1
            // A lone mark followed by three digits groups thousands; so does any mark where
            // the currency has no decimals.
            let isDecimalMark = fractionDigits > 0 && (mixed || separators.count == 1) && after.count != 3 && !after.isEmpty
            if isDecimalMark {
                digits = String(kept[..<last])
                decimals = String(after)
            }
        }
        let whole = digits.filter(\.isNumber)
        guard !whole.isEmpty || !decimals.isEmpty, decimals.count <= max(fractionDigits, 0) else { return nil }
        guard let value = Decimal(string: (whole.isEmpty ? "0" : whole) + (decimals.isEmpty ? "" : "." + decimals), locale: Locale(identifier: "en_US_POSIX")) else {
            return nil
        }
        return isNegative ? -value : value
    }
}
