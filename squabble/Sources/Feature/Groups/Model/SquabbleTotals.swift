import Foundation

/// What a squabble's bills add up to in its current chapter, and each member's share of them,
/// in minor units of its currency. Kept by the server with the balances; payments aren't
/// spending, so they don't count.
nonisolated struct SquabbleTotals: Equatable, Sendable {
    var spentMinor: Int64
    var shares: [String: Int64]

    func share(of uid: String) -> Int64 {
        shares[uid] ?? 0
    }
}
