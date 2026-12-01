import SwiftUI

/// One payment being recorded: who, how much (prefilled with the plan's amount, typed on the
/// bill form's pad for a partial payment), and, when the user is the one paying, the receiver's
/// payment details to send it with. Then Mark as paid (or as received). An amount that would
/// take either of them past zero asks first.
struct SettlePaymentView: View {
    struct Payment: Hashable {
        /// The member on the other side.
        let other: String
        /// The user pays them; otherwise they paid the user.
        let isPaying: Bool
        let suggestedMinor: Int64?
    }

    let payment: Payment
    let group: SquabbleGroup
    let uid: String
    let onRecord: (_ from: String, _ to: String, _ amount: Money) -> Void

    @Environment(\.openURL) private var openURL
    @State private var amount: AmountExpression
    @State private var isConfirmingOvershoot = false
    @State private var copiedID: String?

    init(payment: Payment, group: SquabbleGroup, uid: String, onRecord: @escaping (String, String, Money) -> Void) {
        self.payment = payment
        self.group = group
        self.uid = uid
        self.onRecord = onRecord
        let digits = CurrencyPrecision.fractionDigits(for: group.currencyCode)
        _amount = State(initialValue: payment.suggestedMinor.map {
            AmountExpression(value: Money(minorUnits: $0, currencyCode: group.currencyCode).amount, fractionDigits: digits)
        } ?? AmountExpression(fractionDigits: digits))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    AvatarView(BillText.avatar(of: payment.other, in: group), size: 64)
                    Text(verbatim: title)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                }
                CalculatorReadout(
                    expression: amount,
                    placeholder: "0",
                    suffix: CurrencySymbol.suffix(for: group.currencyCode),
                    isActive: true
                )
                .font(.system(size: 52, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.35)
                .frame(maxWidth: .infinity)
                if payment.isPaying {
                    paymentDetails
                }
            }
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .foregroundStyle(.white)
        .navigationTitle(payment.isPaying
            ? Text("Pay back", comment: "Settle up: title of the page recording a payment the user made.")
            : Text("Got paid", comment: "Settle up: title of the page recording money the user got."))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaBar(edge: .bottom) { bottomBar }
        // The sheet's own background, not the stack's default grey.
        .containerBackground(.clear, for: .navigation)
        .sensoryFeedback(.success, trigger: copiedID) { _, new in new != nil }
    }

    private var title: String {
        let name = BillText.name(of: payment.other, in: group)
        return payment.isPaying
            ? String(localized: "You pay \(name)", comment: "Settle up: above the amount, when the user pays someone; their name.")
            : String(localized: "\(name) pays you", comment: "Settle up: above the amount, when someone pays the user; their name.")
    }

    private var money: Money? {
        guard let value = amount.value, let money = Money(amount: value, currencyCode: group.currencyCode),
              money.minorUnits > 0, money.minorUnits <= Bill.maxTotalMinor
        else { return nil }
        return money
    }

    private var from: String { payment.isPaying ? uid : payment.other }
    private var to: String { payment.isPaying ? payment.other : uid }

    private var bottomBar: some View {
        VStack(spacing: 14) {
            Button(action: record) {
                payment.isPaying
                    ? Text("Mark as paid", comment: "Settle up: button that records the user's payment.")
                    : Text("Mark as received", comment: "Settle up: button that records money the user got.")
            }
            .buttonStyle(.squabblePrimary)
            .disabled(money == nil)
            .padding(.horizontal, 24)
            .confirmationDialog(
                Text("That's more than it takes", comment: "Settle up: title of the warning when the amount is more than settles it."),
                isPresented: $isConfirmingOvershoot,
                titleVisibility: .visible
            ) {
                Button {
                    save()
                } label: {
                    Text("Record it anyway", comment: "Settle up: records an amount that's more than settles it.")
                }
            } message: {
                Text("After this, someone owes the other one instead. Generous, or a typo?", comment: "Settle up: explanation in the warning when the amount is more than settles it.")
            }
            CalculatorPad(showsSeparator: CurrencyPrecision.fractionDigits(for: group.currencyCode) > 0) { key in
                amount.press(key)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
    }

    /// Every way the receiver takes money: bank accounts to copy, links to open.
    @ViewBuilder
    private var paymentDetails: some View {
        let methods = group.members[payment.other]?.paymentMethods ?? []
        VStack(alignment: .leading, spacing: 10) {
            SquabbleSectionHeader(Text("Send it to", comment: "Settle up: heading over the receiver's payment details."))
            if methods.isEmpty {
                Text("No payment details. Ask them, or pay in cash and hope for a receipt.", comment: "Settle up: the receiver has no payment details.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.horizontal, 16)
            } else {
                VStack(spacing: 8) {
                    ForEach(methods) { method in
                        Button {
                            use(method)
                        } label: {
                            PaymentMethodRow(method: method)
                                .overlay(alignment: .trailing) {
                                    Image(systemName: icon(for: method))
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.white.opacity(0.8))
                                        .padding(.trailing, 18)
                                        .contentTransition(.symbolEffect(.replace))
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(hint(for: method))
                    }
                }
            }
        }
    }

    private func icon(for method: PaymentMethod) -> String {
        switch method.kind {
        case .bankAccount: copiedID == method.id ? "checkmark" : "doc.on.doc"
        case .link: "arrow.up.forward"
        }
    }

    private func hint(for method: PaymentMethod) -> Text {
        switch method.kind {
        case .bankAccount: Text("Copies the account number", comment: "Settle up: VoiceOver hint on a bank account.")
        case .link: Text("Opens the payment link", comment: "Settle up: VoiceOver hint on a payment link.")
        }
    }

    private func use(_ method: PaymentMethod) {
        switch method.kind {
        case .bankAccount(let iban, _):
            UIPasteboard.general.string = iban.preferredFormat()
            copiedID = method.id
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                if copiedID == method.id { copiedID = nil }
            }
        case .link(let link):
            if let url = link.url(paying: money) { openURL(url) }
        }
    }

    private func record() {
        guard let money else { return }
        if SettleUpPlan.overshoots(paying: money.minorUnits, from: from, to: to, balances: group.balances ?? [:]) {
            isConfirmingOvershoot = true
        } else {
            save()
        }
    }

    private func save() {
        guard let money else { return }
        onRecord(from, to, money)
    }
}
