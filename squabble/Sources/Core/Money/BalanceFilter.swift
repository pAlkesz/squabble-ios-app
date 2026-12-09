import Foundation

/// Narrows a list by which way the user's money flows: the People and Squabbles tabs' filter
/// menus (`BalanceFilterMenu`), and People's strip. No filter means everything.
nonisolated enum BalanceFilter: CaseIterable, Equatable, Sendable {
    /// Money owed either way.
    case unsettled
    case youOwe
    case owedToYou

    /// Whether a balance from the user's side (positive: they're owed) belongs.
    func matches(_ balance: Int64) -> Bool {
        switch self {
        case .unsettled: balance != 0
        case .youOwe: balance < 0
        case .owedToYou: balance > 0
        }
    }

    /// The filter that still shows something, given what's listed: none once nothing is on that side.
    static func effective(_ filter: BalanceFilter?, balances: [Int64]) -> BalanceFilter? {
        guard let filter, balances.contains(where: filter.matches) else { return nil }
        return filter
    }
}
