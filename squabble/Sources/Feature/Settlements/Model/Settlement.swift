import Foundation

/// Money one member paid another back, outside the app (docs/specs/settlements.md). Always in
/// the squabble's currency, recorded by the payer or the receiver, and never edited: a wrong
/// one is deleted, which keeps it so the chat can say who did it.
nonisolated struct Settlement: Identifiable, Equatable, Sendable {
    let id: String
    /// Who paid.
    var from: String
    /// Who got the money.
    var to: String
    var amountMinor: Int64
    var currencyCode: String
    var date: CalendarDay
    var createdBy: String
    /// Nil only while the server time hasn't been estimated yet.
    var createdAt: Date?
    var updatedBy: String
    var updatedAt: Date?
    var deletedAt: Date?
    /// One emoji per member, by uid, as on a message.
    var reactions: [String: String] = [:]
    /// Stamped by the server when a currency change closes the chapter; nil is the current one.
    var chapter: Int?
    var isPending = false

    var amount: Money { Money(minorUnits: amountMinor, currencyCode: currencyCode) }
    var isDeleted: Bool { deletedAt != nil }

    func involves(_ uid: String) -> Bool {
        from == uid || to == uid
    }
}

extension Settlement {
    /// A payment `uid` records now: `from` paid `to` today, in the amount's currency.
    init(id: String, from: String, to: String, amount: Money, recordedBy uid: String) {
        self.init(
            id: id,
            from: from,
            to: to,
            amountMinor: amount.minorUnits,
            currencyCode: amount.currencyCode,
            date: CalendarDay(.now),
            createdBy: uid,
            createdAt: .now,
            updatedBy: uid,
            updatedAt: .now
        )
    }
}

extension Settlement: FeedItem {}
