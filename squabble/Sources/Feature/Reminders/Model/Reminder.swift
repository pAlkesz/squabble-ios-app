import Foundation

/// A nudge to a member who owes the sender (docs/specs/settlements.md#reminders): stored as what
/// it is, not as a sentence, so every reader gets the cheeky line in their own language. It
/// moves no money and can't be edited or deleted; reacting and replying work as on a payment.
nonisolated struct Reminder: Identifiable, Equatable, Sendable {
    /// Past this the lines stop escalating; later nudges reuse the pettiest ones.
    static let maxLevel = 3

    let id: String
    /// Who's being nudged.
    var to: String
    /// What they owed the sender when it was sent, in the squabble's currency.
    var amountMinor: Int64
    var currencyCode: String
    /// How petty the line is, 0 to `maxLevel`: how many times the sender had already nudged them
    /// since the two last settled.
    var level: Int
    var createdBy: String
    /// Nil only while the server time hasn't been estimated yet.
    var createdAt: Date?
    /// One emoji per member, by uid, as on a message.
    var reactions: [String: String] = [:]
    /// Set on a nudge to claim items on an open bill rather than to pay (docs/specs/claiming.md):
    /// then `to` is empty and there's no amount, so it counts nowhere a debt nudge does.
    var claimNudge: ClaimNudge?
    var isPending = false

    /// Who's asked to say what they had on an open bill.
    struct ClaimNudge: Equatable, Sendable {
        let billID: String
        let people: [String]
    }

    /// A nudge to everyone on `people` to claim their items on an open bill.
    static func claims(id: String, billID: String, people: [String], by uid: String) -> Reminder {
        Reminder(
            id: id, to: "", amountMinor: 0, currencyCode: "", level: 0, createdBy: uid,
            claimNudge: ClaimNudge(billID: billID, people: people)
        )
    }

    var amount: Money { Money(minorUnits: amountMinor, currencyCode: currencyCode) }

    /// The level for a new nudge from `sender` to `debtor`: one more than those already sent since
    /// a payment last went between them, among what's loaded.
    static func nextLevel(from sender: String, to debtor: String, reminders: [Reminder], settlements: [Settlement]) -> Int {
        let lastSettled = settlements
            .filter { !$0.isDeleted && $0.involves(sender) && $0.involves(debtor) }
            .compactMap(\.createdAt)
            .max() ?? .distantPast
        let earlier = reminders.filter { $0.createdBy == sender && $0.to == debtor && ($0.createdAt ?? .now) > lastSettled }
        return min(earlier.count, maxLevel)
    }
}

extension Reminder: FeedItem {}
