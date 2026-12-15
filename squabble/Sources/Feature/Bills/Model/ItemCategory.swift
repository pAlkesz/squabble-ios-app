/// What a bill item is, for its icon: read off a receipt by the cloud reader
/// (docs/specs/receipt-scanning.md, "Categories"). Raw values are stored on bills: never rename one.
nonisolated enum ItemCategory: String, CaseIterable, Codable, Sendable {
    case food
    case drinks
    case alcohol
    case coffee
    case sweets
    case groceries
    case household
    case clothing
    case transport
    case stay
    case entertainment
    case health
    case other
}
