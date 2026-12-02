import Foundation

/// Phrases shared by the payment views.
enum SettlementText {
    /// "You paid Béla", "Anna paid you", "Anna paid Béla".
    static func who(paid settlement: Settlement, in group: SquabbleGroup, me: String?) -> String {
        who(from: settlement.from, paid: settlement.to, in: group, me: me)
    }

    static func who(from payer: String, paid receiver: String, in group: SquabbleGroup, me: String?) -> String {
        if payer == me {
            return String(localized: "You paid \(BillText.name(of: receiver, in: group))", comment: "Payment: the user paid someone back; their name.")
        }
        if receiver == me {
            return String(localized: "\(BillText.name(of: payer, in: group)) paid you", comment: "Payment: someone paid the user back; their name.")
        }
        return String(
            localized: "\(BillText.name(of: payer, in: group)) paid \(BillText.name(of: receiver, in: group))",
            comment: "Payment: one member paid another back; the payer's name, then the receiver's."
        )
    }

    /// The line in place of a deleted payment.
    static func deleted(_ settlement: Settlement, in group: SquabbleGroup, me: String?) -> String {
        deleted(settlement.amount, by: settlement.updatedBy, in: group, me: me)
    }

    static func deleted(_ money: Money, by deleter: String, in group: SquabbleGroup, me: String?) -> String {
        let amount = money.formatted()
        return deleter == me
            ? String(localized: "You deleted a payment of \(amount)", comment: "Chat: line in place of a payment the user deleted; its amount.")
            : String(
                localized: "\(BillText.name(of: deleter, in: group)) deleted a payment of \(amount)",
                comment: "Chat: line in place of a deleted payment; who deleted it, then its amount."
            )
    }
}
