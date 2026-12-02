import SwiftUI

/// What Settle up opens (docs/specs/settlements.md): the payments the plan has for the user,
/// "Pay Béla 62,50 €" when they owe and "Anna pays you 30 €" when they're owed, then "Someone
/// else" for anyone outside it. A row pushes `SettlePaymentView`, which records it. Half height
/// is enough for all that; the sheet grows to full only for an amount of the user's own, which
/// needs the pad, and settles back once they're back at the list.
struct SettleUpSheet: View {
    let group: SquabbleGroup
    let uid: String
    let onRecord: (_ from: String, _ to: String, _ amount: Money) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var path: [Step] = []
    @State private var detent: PresentationDetent = .medium

    enum Step: Hashable {
        case payment(SettlePaymentView.Payment)
        case someoneElse
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(verbatim: BillText.standing(group.balance(of: uid)))
                        .font(.title3.weight(.semibold))
                        .padding(.horizontal, 16)
                    if !plan.paying.isEmpty {
                        section(Text("You pay", comment: "Settle up: heading over the payments the user should make."), plan.paying) { transfer in
                            payment(paying: true, other: transfer.to, suggested: transfer.amountMinor)
                        }
                    }
                    if !plan.receiving.isEmpty {
                        section(Text("Coming your way", comment: "Settle up: heading over the payments the user should get."), plan.receiving) { transfer in
                            payment(paying: false, other: transfer.from, suggested: transfer.amountMinor)
                        }
                    }
                    if others.count > 0 {
                        NavigationLink(value: Step.someoneElse) {
                            HStack(spacing: 14) {
                                Image(systemName: "person.2.fill")
                                    .font(.body)
                                    .frame(width: 44, height: 44)
                                    .background(.white.opacity(0.14), in: .circle)
                                Text("Someone else", comment: "Settle up: row for recording a payment to or from someone outside the suggestions.")
                                Spacer(minLength: 8)
                                chevron
                            }
                            .padding(.horizontal, 16)
                            .frame(minHeight: 64)
                            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
            .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
            .foregroundStyle(.white)
            .navigationTitle(Text("Settle up", comment: "Settle up: the composer's button and the title of its sheet."))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .payment(let payment):
                    SettlePaymentView(
                        payment: payment,
                        group: group,
                        uid: uid,
                        onTypeAmount: { withAnimation(.snappy) { detent = .large } }
                    ) { from, to, amount in
                        onRecord(from, to, amount)
                        dismiss()
                    }
                case .someoneElse:
                    someoneElse
                }
            }
        }
        .tint(.white)
        .presentationDetents([.medium, .large], selection: $detent)
        .onChange(of: path) {
            if path.isEmpty { withAnimation(.snappy) { detent = .medium } }
        }
    }

    private var plan: (paying: [SettleUpPlan.Transfer], receiving: [SettleUpPlan.Transfer]) {
        SettleUpPlan(balances: group.balances ?? [:]).transfers(involving: uid)
    }

    private var others: [GroupMember] {
        group.currentMembers.filter { $0.id != uid }
    }

    /// Someone outside the plan: the user pays them while the user owes, and records money
    /// coming in while they're owed.
    private var someoneElse: some View {
        let paying = group.balance(of: uid).minorUnits <= 0
        return ScrollView {
            VStack(spacing: 0) {
                ForEach(others) { member in
                    NavigationLink(value: Step.payment(SettlePaymentView.Payment(other: member.id, isPaying: paying, suggestedMinor: nil))) {
                        personRow(member.id) {
                            chevron
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .foregroundStyle(.white)
        .navigationTitle(paying
            ? Text("Who did you pay?", comment: "Settle up: title of the member list when the user records a payment they made.")
            : Text("Who paid you?", comment: "Settle up: title of the member list when the user records money they got."))
        .navigationBarTitleDisplayMode(.inline)
        .containerBackground(.clear, for: .navigation)
    }

    private func section(_ title: Text, _ transfers: [SettleUpPlan.Transfer], step: @escaping (SettleUpPlan.Transfer) -> Step) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SquabbleSectionHeader(title)
            VStack(spacing: 0) {
                ForEach(transfers, id: \.self) { transfer in
                    let other = transfer.from == uid ? transfer.to : transfer.from
                    NavigationLink(value: step(transfer)) {
                        personRow(other) {
                            Text(verbatim: Money(minorUnits: transfer.amountMinor, currencyCode: group.currencyCode).formatted())
                                .monospacedDigit()
                            chevron
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }

    private func payment(paying: Bool, other: String, suggested: Int64) -> Step {
        .payment(SettlePaymentView.Payment(other: other, isPaying: paying, suggestedMinor: suggested))
    }

    private func personRow(_ person: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 14) {
            AvatarView(BillText.avatar(of: person, in: group), size: 44)
            Text(verbatim: BillText.name(of: person, in: group))
                .lineLimit(1)
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .contentShape(.rect)
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white.opacity(0.5))
            .accessibilityHidden(true)
    }
}
