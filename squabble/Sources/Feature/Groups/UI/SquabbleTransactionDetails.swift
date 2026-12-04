import SwiftUI

/// The details sheet of a bill or payment tapped in the info page's Transactions card or the
/// full list, looked up live so an edit shows straight away and a deleted one closes.
struct SquabbleTransactionDetails: ViewModifier {
    @Binding var opened: SquabbleTransactions.Item?
    let transactions: SquabbleTransactions
    let group: SquabbleGroup
    let uid: String?

    func body(content: Content) -> some View {
        content.sheet(item: $opened) { item in
            switch item {
            case .bill(let opened):
                if let uid, let bill = transactions.bill(id: opened.id), !bill.isDeleted {
                    BillDetailView(
                        bill: bill,
                        group: group,
                        uid: uid,
                        onSave: { transactions.save($0) },
                        onDelete: { transactions.delete(bill, by: uid) }
                    )
                    .presentationBackground(Color.backdropDeep)
                }
            case .settlement(let opened):
                if let uid, let settlement = transactions.settlement(id: opened.id), !settlement.isDeleted {
                    SettlementDetailView(settlement: settlement, group: group, uid: uid) {
                        transactions.delete(settlement, by: uid)
                    }
                    .presentationBackground(Color.backdropDeep)
                }
            }
        }
    }
}

extension View {
    func transactionDetails(_ opened: Binding<SquabbleTransactions.Item?>, in transactions: SquabbleTransactions, group: SquabbleGroup, uid: String?) -> some View {
        modifier(SquabbleTransactionDetails(opened: opened, transactions: transactions, group: group, uid: uid))
    }
}
