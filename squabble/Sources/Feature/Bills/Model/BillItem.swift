/// A line on an itemized bill, split equally among the people who had it.
nonisolated struct BillItem: Identifiable, Equatable, Sendable {
    let id: String
    var name: String
    var amountMinor: Int64
    var sharedBy: Set<String>
    /// The receipt line a unit came from: "3 × Beer" is three items with the same line, so the
    /// split page can show them together (docs/specs/receipt-scanning.md, "Quantities").
    var line: String?

    static let maxNameLength = 80
    /// The security rules' limit.
    static let maxCount = 200
}
