import SwiftUI

/// One payment being recorded: who, how much (the plan's amount, or one of the user's own typed
/// on the bill form's pad, which first asks the sheet to grow), and, when the user is the one
/// paying, the receiver's payment details to send it with. Then Mark as paid (or as received),
/// the one thing the page is for: changing the person or the amount are quiet taps on them.
/// An amount that would take either of them past zero asks first.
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
    let canChangePerson: Bool
    let onChangePerson: () -> Void
    /// Nudges them about the amount; only for someone the plan says owes the user.
    let onRemind: ((Money) -> Void)?
    /// The pad is coming up: the sheet needs its full height.
    let onTypeAmount: () -> Void
    let onRecord: (_ from: String, _ to: String, _ amount: Money) -> Void

    @Environment(\.openURL) private var openURL
    @State private var amount: AmountExpression
    @State private var isConfirmingOvershoot = false
    @State private var copiedID: String?
    @State private var isTypingAmount: Bool

    init(
        payment: Payment,
        group: SquabbleGroup,
        uid: String,
        canChangePerson: Bool,
        onChangePerson: @escaping () -> Void,
        onRemind: ((Money) -> Void)?,
        onTypeAmount: @escaping () -> Void,
        onRecord: @escaping (String, String, Money) -> Void
    ) {
        self.payment = payment
        self.group = group
        self.uid = uid
        self.canChangePerson = canChangePerson
        self.onChangePerson = onChangePerson
        self.onRemind = onRemind
        self.onTypeAmount = onTypeAmount
        self.onRecord = onRecord
        _isTypingAmount = State(initialValue: payment.suggestedMinor == nil)
        let digits = CurrencyPrecision.fractionDigits(for: group.currencyCode)
        _amount = State(initialValue: payment.suggestedMinor.map {
            AmountExpression(value: Money(minorUnits: $0, currencyCode: group.currencyCode).amount, fractionDigits: digits)
        } ?? AmountExpression(fractionDigits: digits))
    }

    var body: some View {
        ScrollView {
            // Compact enough for half height, payment details included.
            VStack(spacing: 18) {
                person
                VStack(spacing: 10) {
                    Group {
                        if isTypingAmount {
                            CalculatorReadout(
                                expression: amount,
                                placeholder: "0",
                                suffix: CurrencySymbol.suffix(for: group.currencyCode),
                                isActive: true
                            )
                        } else {
                            // The suggestion as money, "25,00 €": the pad's readout drops the zeros.
                            Text(verbatim: money?.formatted() ?? "")
                        }
                    }
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.35)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    if !isTypingAmount {
                        // Quiet on purpose: paying what the plan says is the common case.
                        Button(action: typeAmount) {
                            Text("Another amount", comment: "Settle up: button that lets the user type an amount of their own instead of the suggested one.")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.6))
                                .padding(.horizontal, 12)
                                .frame(minHeight: 32)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .contentShape(.rect)
                .onTapGesture { if !isTypingAmount { typeAmount() } }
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
        // Someone outside the plan has no amount to suggest: straight to the pad, at full height.
        .onAppear { if isTypingAmount { onTypeAmount() } }
        .safeAreaBar(edge: .bottom) { bottomBar }
        // The sheet's own background, not the stack's default grey.
        .containerBackground(.clear, for: .navigation)
        .sensoryFeedback(.success, trigger: copiedID) { _, new in new != nil }
    }

    /// Who it's with; tapping it picks someone else, when there's anyone to pick.
    @ViewBuilder
    private var person: some View {
        let label = HStack(spacing: 10) {
            AvatarView(BillText.avatar(of: payment.other, in: group), size: 36)
            Text(verbatim: title)
                .font(.headline)
                .lineLimit(2)
            if canChangePerson {
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .accessibilityHidden(true)
            }
        }
        if canChangePerson {
            Button(action: onChangePerson) {
                label
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Picks someone else", comment: "Settle up: VoiceOver hint on the person a payment is with."))
        } else {
            label
        }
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
            HStack(spacing: 12) {
                if let onRemind, let money {
                    // Beside the primary, not instead of it: recording money in is still one tap.
                    Button {
                        onRemind(money)
                    } label: {
                        Label {
                            Text("Remind", comment: "Settle up: button that sends the person who owes a cheeky reminder in the chat.")
                        } icon: {
                            Image(systemName: "bell.fill")
                        }
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 50)
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .accessibilityHint(Text("Sends them a nudge in the chat", comment: "Settle up: VoiceOver hint on Remind."))
                }
                Button(action: record) {
                    payment.isPaying
                        ? Text("Mark as paid", comment: "Settle up: button that records the user's payment.")
                        : Text("Mark as received", comment: "Settle up: button that records money the user got.")
                }
                .buttonStyle(.squabblePrimary)
                .disabled(money == nil)
            }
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
            if isTypingAmount {
                CalculatorPad(showsSeparator: CurrencyPrecision.fractionDigits(for: group.currencyCode) > 0) { key in
                    amount.press(key)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
    }

    /// Every way the receiver takes money, as a row of chips: a bank account copies its number,
    /// a link opens with the amount where it can.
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
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(methods) { method in
                            Button {
                                use(method)
                            } label: {
                                chip(for: method)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: "\(chipTitle(for: method)), \(method.displayValue)"))
                            .accessibilityHint(hint(for: method))
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                // Edge to edge, so a chip that doesn't fit runs off the sheet rather than the padding.
                .padding(.horizontal, -16)
            }
        }
    }

    private func chip(for method: PaymentMethod) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol(for: method))
                .font(.subheadline)
            Text(verbatim: chipTitle(for: method))
                .font(.subheadline.weight(.semibold))
            Image(systemName: icon(for: method))
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.7))
                .contentTransition(.symbolEffect(.replace))
        }
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(.white.opacity(0.1), in: .capsule)
        .contentShape(.capsule)
    }

    private func symbol(for method: PaymentMethod) -> String {
        switch method.kind {
        case .bankAccount: "building.columns"
        case .link: "link"
        }
    }

    /// The provider, or the account's last four characters: "PayPal", "··3000".
    private func chipTitle(for method: PaymentMethod) -> String {
        switch method.kind {
        case .bankAccount(let iban, _):
            "··" + String(iban.preferredFormat().filter { $0.isLetter || $0.isNumber }.suffix(4))
        case .link(let link):
            link.provider.name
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

    /// From an empty amount: it's the user's own, not an edit of the suggestion.
    private func typeAmount() {
        onTypeAmount()
        amount = AmountExpression(fractionDigits: CurrencyPrecision.fractionDigits(for: group.currencyCode))
        withAnimation(.snappy) { isTypingAmount = true }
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
