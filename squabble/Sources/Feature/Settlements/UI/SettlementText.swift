import Foundation

/// Phrases shared by the payment views.
enum SettlementText {
    /// "You paid Béla", "Anna paid you", "Anna paid Béla".
    static func who(paid settlement: Settlement, in group: SquabbleGroup, me: String?) -> String {
        if settlement.from == me {
            return String(localized: "You paid \(BillText.name(of: settlement.to, in: group))", comment: "Payment: the user paid someone back; their name.")
        }
        if settlement.to == me {
            return String(localized: "\(BillText.name(of: settlement.from, in: group)) paid you", comment: "Payment: someone paid the user back; their name.")
        }
        return String(
            localized: "\(BillText.name(of: settlement.from, in: group)) paid \(BillText.name(of: settlement.to, in: group))",
            comment: "Payment: one member paid another back; the payer's name, then the receiver's."
        )
    }

    /// The line in place of a deleted payment.
    static func deleted(_ settlement: Settlement, in group: SquabbleGroup, me: String?) -> String {
        let amount = settlement.amount.formatted()
        return settlement.updatedBy == me
            ? String(localized: "You deleted a payment of \(amount)", comment: "Chat: line in place of a payment the user deleted; its amount.")
            : String(
                localized: "\(BillText.name(of: settlement.updatedBy, in: group)) deleted a payment of \(amount)",
                comment: "Chat: line in place of a deleted payment; who deleted it, then its amount."
            )
    }
}
