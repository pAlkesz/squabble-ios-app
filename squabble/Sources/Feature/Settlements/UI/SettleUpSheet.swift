import SwiftUI

/// What Settle up opens (docs/specs/settlements.md): straight onto the user's first payment in the
/// plan, "You pay Béla 62,50 €" or "Anna pays you 30 €", so settling is one tap. Changing the
/// person pushes a picker (the plan's other payments, then everyone else); changing the amount
/// brings up the pad, which grows the sheet to full height. Half height holds everything else.
struct SettleUpSheet: View {
    let group: SquabbleGroup
    let uid: String
    /// Sends `debtor` a reminder about `amount` in the chat.
    let onRemind: (_ debtor: String, _ amount: Money) -> Void
    let onRecord: (_ from: String, _ to: String, _ amount: Money) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var path: [Step] = []
    @State private var detent: PresentationDetent = .medium
    @State private var payment: SettlePaymentView.Payment?

    enum Step: Hashable {
        case pickPerson
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let current = payment ?? firstPayment {
                    SettlePaymentView(
                        payment: current,
                        group: group,
                        uid: uid,
                        canChangePerson: others.count > 1,
                        onChangePerson: { path.append(.pickPerson) },
                        // Only someone the plan says owes the user: a nudge needs a debt.
                        onRemind: current.isPaying || current.suggestedMinor == nil ? nil : { amount in
                            onRemind(current.other, amount)
                            dismiss()
                        },
                        onTypeAmount: { withAnimation(.snappy) { detent = .large } }
                    ) { from, to, amount in
                        onRecord(from, to, amount)
                        dismiss()
                    }
                    // A new person starts the page over: their amount, their details.
                    .id(current)
                } else {
                    picker
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .navigationDestination(for: Step.self) { _ in picker }
        }
        .tint(.white)
        .presentationDetents([.medium, .large], selection: $detent)
    }

    private var plan: (paying: [SettleUpPlan.Transfer], receiving: [SettleUpPlan.Transfer]) {
        SettleUpPlan(balances: group.balances ?? [:]).transfers(involving: uid)
    }

    /// The plan's payments for the user, as pages: the ones they make first.
    private var plannedPayments: [SettlePaymentView.Payment] {
        plan.paying.map { .init(other: $0.to, isPaying: true, suggestedMinor: $0.amountMinor) }
            + plan.receiving.map { .init(other: $0.from, isPaying: false, suggestedMinor: $0.amountMinor) }
    }

    private var firstPayment: SettlePaymentView.Payment? { plannedPayments.first }

    private var others: [GroupMember] {
        group.currentMembers.filter { $0.id != uid }
    }

    /// Members outside the plan: the user pays them while the user owes, and records money
    /// coming in while they're owed.
    private var unplanned: [SettlePaymentView.Payment] {
        let planned = Set(plannedPayments.map(\.other))
        let paying = group.balance(of: uid).minorUnits <= 0
        return others.filter { !planned.contains($0.id) }
            .map { .init(other: $0.id, isPaying: paying, suggestedMinor: nil) }
    }

    private var picker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                let paying = plannedPayments.filter(\.isPaying)
                let receiving = plannedPayments.filter { !$0.isPaying }
                if !paying.isEmpty {
                    section(Text("You pay", comment: "Settle up: heading over the payments the user should make."), paying)
                }
                if !receiving.isEmpty {
                    section(Text("Coming your way", comment: "Settle up: heading over the payments the user should get."), receiving)
                }
                if !unplanned.isEmpty {
                    section(Text("Someone else", comment: "Settle up: heading over members outside the suggested payments."), unplanned)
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
        .navigationTitle(Text("Who's it with?", comment: "Settle up: title of the list for picking who a payment is with."))
        .navigationBarTitleDisplayMode(.inline)
        // The sheet's own background, not the stack's default grey.
        .containerBackground(.clear, for: .navigation)
    }

    private func section(_ title: Text, _ payments: [SettlePaymentView.Payment]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SquabbleSectionHeader(title)
            VStack(spacing: 0) {
                ForEach(payments, id: \.self) { option in
                    Button {
                        choose(option)
                    } label: {
                        personRow(option)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }

    private func personRow(_ option: SettlePaymentView.Payment) -> some View {
        HStack(spacing: 14) {
            AvatarView(BillText.avatar(of: option.other, in: group), size: 44)
            Text(verbatim: BillText.name(of: option.other, in: group))
                .lineLimit(1)
            Spacer(minLength: 8)
            if let minor = option.suggestedMinor {
                Text(verbatim: Money(minorUnits: minor, currencyCode: group.currencyCode).formatted())
                    .monospacedDigit()
            }
            if option.other == (payment ?? firstPayment)?.other {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .accessibilityLabel(Text("Selected", comment: "Settle up: VoiceOver label on the person the payment is with now."))
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .contentShape(.rect)
    }

    /// Back to the payment page with them on it: half height for a suggested amount, while one
    /// outside the plan opens on the pad, which grows the sheet itself.
    private func choose(_ option: SettlePaymentView.Payment) {
        payment = option
        if option.suggestedMinor != nil {
            withAnimation(.snappy) { detent = .medium }
        }
        path.removeAll()
    }
}
