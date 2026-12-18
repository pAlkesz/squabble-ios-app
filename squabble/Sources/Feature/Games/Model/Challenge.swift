import Foundation

/// Who may challenge a bill (docs/specs/games.md, "Who can challenge"), as the app sees it, so the
/// button only shows where `objectToBill` would agree. The server checks again.
nonisolated enum Challenge {
    /// What the user pays of the bill: on an open bill, what the claims give now.
    static func share(of uid: String, in bill: Bill) -> Int64 {
        if bill.isOpen,
           let shares = BillClaims.shares(billID: bill.id, totalMinor: bill.totalMinor, items: bill.items, claims: bill.claims, paidBy: bill.paidBy) {
            return shares[uid] ?? 0
        }
        return bill.shares[uid] ?? 0
    }

    /// `duels` are the bill's that are loaded.
    static func canChallenge(_ bill: Bill, as uid: String, in group: SquabbleGroup, duels: [Duel]) -> Bool {
        let members = Set(group.currentMembers.map(\.id))
        guard !group.isArchived, !bill.isDeleted, !bill.isPending,
              bill.paidBy != uid, members.contains(uid), members.contains(bill.paidBy),
              share(of: uid, in: bill) != 0
        else { return false }
        let earlier = duels.filter { $0.billID == bill.id }
        return !earlier.contains { $0.status == .open || $0.challengerID == uid }
    }
}
