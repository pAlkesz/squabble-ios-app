import Foundation

/// Who should pay whom to bring a squabble to zero in as few payments as possible: the one who
/// owes the most pays the one owed the most, again and again (docs/specs/bills.md, "Balances").
/// Ties go by uid, so every phone suggests the same payments.
nonisolated struct SettleUpPlan: Equatable, Sendable {
    struct Transfer: Equatable, Hashable, Sendable {
        let from: String
        let to: String
        let amountMinor: Int64
    }

    let transfers: [Transfer]

    /// Balances in minor units by uid, positive when owed; they should add up to zero. If they
    /// don't (a balance not yet recounted), the plan settles what it can.
    init(balances: [String: Int64]) {
        var debtors = balances.filter { $0.value < 0 }.map { (uid: $0.key, amount: -$0.value) }
        var creditors = balances.filter { $0.value > 0 }.map { (uid: $0.key, amount: $0.value) }
        var transfers: [Transfer] = []
        let largestFirst: ((uid: String, amount: Int64), (uid: String, amount: Int64)) -> Bool = {
            $0.amount != $1.amount ? $0.amount > $1.amount : $0.uid < $1.uid
        }
        while true {
            debtors.sort(by: largestFirst)
            creditors.sort(by: largestFirst)
            guard let debtor = debtors.first, let creditor = creditors.first else { break }
            let amount = min(debtor.amount, creditor.amount)
            transfers.append(Transfer(from: debtor.uid, to: creditor.uid, amountMinor: amount))
            debtors[0].amount -= amount
            creditors[0].amount -= amount
            debtors.removeAll { $0.amount == 0 }
            creditors.removeAll { $0.amount == 0 }
        }
        self.transfers = transfers
    }

    /// What the user pays, and what's paid to them.
    func transfers(involving uid: String) -> (paying: [Transfer], receiving: [Transfer]) {
        (transfers.filter { $0.from == uid }, transfers.filter { $0.to == uid })
    }

    /// Recording this payment would leave the payer owed or the receiver owing: more than
    /// settles it. Allowed, but worth a word first.
    static func overshoots(paying amountMinor: Int64, from payer: String, to receiver: String, balances: [String: Int64]) -> Bool {
        (balances[payer] ?? 0) + amountMinor > 0 || (balances[receiver] ?? 0) - amountMinor < 0
    }
}
