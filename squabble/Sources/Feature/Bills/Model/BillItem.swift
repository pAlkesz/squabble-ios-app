/// A line on an itemized bill, split equally among the people who had it.
nonisolated struct BillItem: Identifiable, Equatable, Sendable {
    let id: String
    var name: String
    var amountMinor: Int64
    var sharedBy: Set<String>
    /// The receipt line a unit came from: "3 × Beer" is three items with the same line, so the
    /// split page can show them together (docs/specs/receipt-scanning.md, "Quantities").
    var line: String?
    /// Its name in each app language, from a scanned receipt in another one, keyed by
    /// `AppLanguage` code; `name` stays as printed (docs/specs/receipt-scanning.md, "Translating").
    var translations: [String: String] = [:]
    /// The receipt's language, when it was translated.
    var language: String?
    /// What it is, for its icon; nil on items not read by the cloud reader.
    var category: ItemCategory?

    /// The name to show a reader of `language`, translated where there's one.
    func name(in language: String, translated: Bool) -> String {
        translated ? translations[language] ?? name : name
    }

    static let maxNameLength = 80
    /// The security rules' limit.
    static let maxCount = 200
}
