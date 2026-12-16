import Foundation

/// Someone paid for something, and how it's split (docs/specs/bills.md).
nonisolated struct Bill: Identifiable, Equatable, Sendable {
    enum Split: String, Sendable {
        case equally
        case exactly
        /// By `weights` in hundredths of a percent, adding up to 10,000.
        case percent
        /// By `weights` as whole shares.
        case shares
        /// Each of `items` among the people who had it; the rest of the total in proportion.
        case byItem
    }

    /// A bill in another currency, converted into the squabble's at the rate of its day.
    /// Written only by the server (docs/specs/bills.md, "Frozen conversions").
    struct Conversion: Equatable, Sendable {
        let currencyCode: String
        let totalMinor: Int64
        let shares: [String: Int64]

        var total: Money { Money(minorUnits: totalMinor, currencyCode: currencyCode) }
    }

    static let maxTitleLength = 50
    /// The security rules' and the server's limit.
    static let maxTotalMinor: Int64 = 1_000_000_000_000

    let id: String
    var title: String
    var date: CalendarDay
    var currencyCode: String
    var totalMinor: Int64
    var paidBy: String
    var split: Split
    /// What was entered for a percent or shares split, so an edit opens as it was entered.
    var weights: [String: Int64]?
    /// Only on a bill split by item.
    var items: [BillItem] = []
    /// Minor units by uid; adds up to `totalMinor`.
    var shares: [String: Int64]
    /// Nil in the squabble's own currency, and until the server has converted it.
    var conversion: Conversion?
    var createdBy: String
    /// Nil only for a bill whose server time hasn't been estimated yet.
    var createdAt: Date?
    var updatedBy: String
    var updatedAt: Date?
    /// Deleted bills stay, so the chat can say who deleted them.
    var deletedAt: Date?
    /// One emoji per member, by uid, as on a message.
    var reactions: [String: String] = [:]
    /// Stamped by the server when a currency change closes the chapter; nil is the current one.
    var chapter: Int?
    /// Still open for everyone to claim their items; `shares` then follow `claims`
    /// (docs/specs/claiming.md).
    var isOpen = false
    /// Item ids by uid, on an open bill; an empty set is someone who had nothing.
    var claims: BillClaims.Claims = [:]
    var isPending = false

    var total: Money { Money(minorUnits: totalMinor, currencyCode: currencyCode) }
    var isDeleted: Bool { deletedAt != nil }
    var isEdited: Bool { !isDeleted && createdAt != updatedAt }

    /// The items with what's claimed so far as `sharedBy`.
    var claimedItems: [BillItem] { BillClaims.claimed(items, claims: claims) }

    var claimedItemCount: Int { claimedItems.count { !$0.sharedBy.isEmpty } }

    /// Current members who haven't claimed anything nor said they had nothing.
    func unanswered(in group: SquabbleGroup) -> [String] {
        group.currentMembers.map(\.id).filter { claims[$0] == nil }
    }

    func share(of uid: String) -> Money {
        Money(minorUnits: shares[uid] ?? 0, currencyCode: currencyCode)
    }

    /// What this bill does to someone's balance: positive means they're owed.
    func effect(on uid: String) -> Money {
        Money(minorUnits: (paidBy == uid ? totalMinor : 0) - (shares[uid] ?? 0), currencyCode: currencyCode)
    }

    /// Paying or sharing.
    func involves(_ uid: String) -> Bool {
        paidBy == uid || (shares[uid] ?? 0) != 0
    }
}
