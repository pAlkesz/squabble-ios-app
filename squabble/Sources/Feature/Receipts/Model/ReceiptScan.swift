/// What a reader made of a receipt, as printed: amounts are the receipt's own text ("1 490",
/// "12,50"), never numbers a model worked out. `ReceiptReview` parses and checks them
/// (docs/specs/receipt-scanning.md, "The receipt structure").
nonisolated struct ReceiptScan: Codable, Equatable, Sendable {
    struct Line: Codable, Equatable, Sendable {
        var name: String
        /// Whole units; a weighed item is one.
        var quantity: Int
        /// The line's total, any discount printed under it already taken off.
        var amount: String
        /// Its name in each app language that isn't the receipt's own, keyed by `AppLanguage` code.
        var translations: [String: String]? = nil
        /// An `ItemCategory` raw value; only the cloud reader tells. Kept as text so a category
        /// this version doesn't know reads as other rather than failing the scan.
        var category: String? = nil
    }

    struct Extra: Codable, Equatable, Sendable {
        enum Kind: String, Codable, CaseIterable, Sendable {
            case serviceCharge
            case tip
            case discount
            case rounding
            case other
        }

        var kind: Kind
        var label: String
        /// Signed: a discount or a rounding down starts with a minus.
        var amount: String
        var translations: [String: String]? = nil
    }

    var merchant: String?
    /// What kind of place it is ("Greek restaurant"), by `AppLanguage` code; only the cloud
    /// reader tells. The title when there's no name.
    var place: [String: String]? = nil
    /// An ISO code, when printed or obvious.
    var currency: String?
    /// The receipt's language, ISO 639-1; only the cloud reader tells.
    var language: String? = nil
    var lines: [Line]
    var extras: [Extra]
    var total: String?
}
