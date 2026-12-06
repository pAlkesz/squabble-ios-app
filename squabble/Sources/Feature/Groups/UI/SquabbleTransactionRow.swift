import SwiftUI

/// A bill or payment in the info page's Transactions card, as in Revolut's: an icon (or the
/// payer's avatar) with a small badge, what it was, when and the user's part, and its amount.
struct SquabbleTransactionRow: View {
    let item: SquabbleTransactions.Item
    let group: SquabbleGroup
    let me: String?
    /// In the full list the day is in the section header, so only the time is needed.
    var showsTimeOnly = false

    var body: some View {
        HStack(spacing: 14) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: title)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: amount.formatted())
                        .font(.callout)
                        .monospacedDigit()
                        .fixedSize()
                }
                subtitle
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }

    @ViewBuilder
    private var icon: some View {
        switch item {
        case .bill(let bill):
            Image(systemName: "list.bullet.rectangle.portrait.fill")
                .font(.title3)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.12), in: .circle)
                .overlay(alignment: .bottomTrailing) {
                    AvatarView(BillText.avatar(of: bill.paidBy, in: group), size: 20)
                        .overlay { Circle().strokeBorder(Color.backdropDeep, lineWidth: 2) }
                        .offset(x: 4, y: 4)
                }
        case .settlement(let settlement):
            let other = settlement.from == me ? settlement.to : settlement.from
            AvatarView(BillText.avatar(of: other, in: group), size: 44)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: settlement.to == me ? "arrow.left" : "arrow.right")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(Color.backdropDeep)
                        .frame(width: 20, height: 20)
                        .background(.white, in: .circle)
                        .overlay { Circle().strokeBorder(Color.backdropDeep, lineWidth: 2) }
                        .offset(x: 4, y: 4)
                }
        }
    }

    private var title: String {
        switch item {
        case .bill(let bill): bill.title
        case .settlement(let settlement): SettlementText.who(paid: settlement, in: group, me: me)
        }
    }

    /// What counts in the squabble: a bill in another currency by its converted total.
    private var amount: Money {
        switch item {
        case .bill(let bill):
            if let conversion = bill.conversion, conversion.currencyCode == group.currencyCode { return conversion.total }
            return bill.total
        case .settlement(let settlement):
            return settlement.amount
        }
    }

    /// The user's part of a bill in colour: green for what they lent, red for what they owe.
    private var subtitle: Text {
        let when = showsTimeOnly
            ? item.date.formatted(date: .omitted, time: .shortened)
            : ActivityDate.text(for: item.date)
        guard case .bill(let bill) = item else { return Text(verbatim: when) }
        let side = BillSide(bill: bill, uid: me)
        let part: Text = switch side {
        case .youOwe:
            Text(verbatim: "\(side.title(in: group)) \(side.amount.formatted())").foregroundStyle(Color.balanceRedTop)
        case .owedToYou:
            Text(verbatim: "\(side.title(in: group)) \(side.amount.formatted())").foregroundStyle(Color.backdropTop)
        case .even, .notInvolved:
            Text(verbatim: side.title(in: group))
        }
        return Text("\(when) · \(part)", comment: "Squabble info, a bill in Transactions: when it was added, then the user's part in it ('You lent 12 €').")
    }
}
