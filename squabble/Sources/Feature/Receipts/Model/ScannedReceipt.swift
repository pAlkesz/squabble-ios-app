/// A checked receipt, ready for the bill form: its total and its items, one per unit.
nonisolated struct ScannedReceipt: Equatable, Sendable {
    /// The shop's name, when one was read.
    let title: String?
    let total: Money
    let items: [BillItem]
}
