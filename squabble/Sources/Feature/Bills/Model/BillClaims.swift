/// Who has claimed what on an open bill, and the shares that makes (docs/specs/claiming.md).
/// The `updateBalances` function works them out the same way (`functions/src/claims.ts`), so a
/// claim shows at once, offline too, and the server's shares agree when they arrive.
nonisolated enum BillClaims {
    /// Item ids by uid. An empty set is someone who said they had nothing.
    typealias Claims = [String: Set<String>]

    /// Who claimed each item, sorted, leaving out ids that aren't on the bill.
    static func claimers(_ items: [BillItem], claims: Claims) -> [String: [String]] {
        var result: [String: [String]] = [:]
        for item in items {
            result[item.id] = claims.filter { $0.value.contains(item.id) }.keys.sorted()
        }
        return result
    }

    /// The items with their claimers as `sharedBy`; an item nobody claimed is the payer's.
    static func resolved(_ items: [BillItem], claims: Claims, paidBy: String) -> [BillItem] {
        let owners = claimers(items, claims: claims)
        return items.map { item in
            var item = item
            let people = owners[item.id] ?? []
            item.sharedBy = people.isEmpty ? [paidBy] : Set(people)
            return item
        }
    }

    /// The items with only what's claimed in `sharedBy`, for the claim page.
    static func claimed(_ items: [BillItem], claims: Claims) -> [BillItem] {
        let owners = claimers(items, claims: claims)
        return items.map { item in
            var item = item
            item.sharedBy = Set(owners[item.id] ?? [])
            return item
        }
    }

    /// Each item among whoever claimed it, an unclaimed one on the payer, and the rest of the
    /// total in proportion; zeros left out. Nil when it can't be split.
    static func shares(billID: String, totalMinor: Int64, items: [BillItem], claims: Claims, paidBy: String) -> [String: Int64]? {
        guard !items.isEmpty else { return nil }
        let resolved = resolved(items, claims: claims, paidBy: paidBy)
        let people = resolved.reduce(into: Set([paidBy])) { $0.formUnion($1.sharedBy) }
        let order = BillSplit.rotated(Array(people), by: billID)
        guard let shares = try? BillSplit.byItem(totalMinor, items: resolved, among: order) else { return nil }
        return shares.filter { $0.value != 0 }
    }

    /// The claims the ticks on `items` make, by uid; people with nothing are left out.
    static func claims(from items: [BillItem]) -> Claims {
        var result: Claims = [:]
        for item in items {
            for uid in item.sharedBy { result[uid, default: []].insert(item.id) }
        }
        return result
    }
}
