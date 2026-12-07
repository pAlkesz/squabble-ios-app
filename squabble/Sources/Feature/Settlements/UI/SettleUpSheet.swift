import FactoryKit
import SwiftUI

/// What Settle up opens (docs/specs/settlements.md): the user's side of the plan as a list, "You
/// pay Anna 150 €", "Béla pays you 14 €", with the first one picked, so settling is one tap on
/// Mark as paid (or Mark as received, or Remind). Tapping another row picks that one. Only the
/// plan's payments, at the plan's amounts: no amounts of the user's own, no one outside it.
struct SettleUpSheet: View {
    let group: SquabbleGroup
    let uid: String
    /// The member whose payment starts picked (from a member's row on the info page); the
    /// plan's first payment otherwise.
    var preselected: String?
    /// Sends `debtor` a reminder about `amount` in the chat.
    let onRemind: (_ debtor: String, _ amount: Money) -> Void
    let onRecord: (_ from: String, _ to: String, _ amount: Money) -> Void

    @Environment(\.dismiss) private var dismiss
    @Injected(\.groupPaymentRepository) private var paymentCopies
    /// Members' payment details by uid; `nil` until the first answer, usually from the cache.
    @State private var paymentMethods: [String: [PaymentMethod]]?
    @State private var selectedID: String?
    /// The list and details, and the bars around them: together, the height the sheet needs.
    @State private var contentHeight: CGFloat = 0
    @State private var chromeHeight: CGFloat = 0
    @State private var detent: PresentationDetent = .medium

    struct Payment: Identifiable, Hashable {
        /// The member on the other side.
        let other: String
        /// The user pays them; otherwise they pay the user.
        let isPaying: Bool
        let amount: Money

        var id: String { other }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if payments.isEmpty {
                        Text("Nothing to settle right now. Suspicious.", comment: "Settle up: the plan has no payments for the user, e.g. while balances are still being worked out.")
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 24)
                    } else {
                        list
                        details
                    }
                }
                .padding(16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            // The nav bar above and the buttons below, home indicator included.
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: { chromeHeight = $0 }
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
            .safeAreaBar(edge: .bottom) {
                if let selected { actions(for: selected) }
            }
        }
        .tint(.white)
        // Exactly as tall as what's in it, so one payment isn't a half-empty sheet; a long list
        // can still be dragged to full height.
        .presentationDetents([fitted, .large], selection: $detent)
        .onChange(of: fitted) { old, new in
            guard detent == old || detent == .medium else { return }
            withAnimation(.snappy) { detent = new }
        }
        .sensoryFeedback(.selection, trigger: selectedID)
        .task { await observePaymentMethods() }
    }

    private func observePaymentMethods() async {
        do {
            for try await methods in paymentCopies.paymentMethods(in: group.id) {
                paymentMethods = methods
            }
        } catch {
            guard !Task.isCancelled else { return }
            AppLog.error(error, "Payment details listener failed")
            // Shown as no details rather than waiting forever.
            paymentMethods = paymentMethods ?? [:]
        }
    }

    private var fitted: PresentationDetent {
        contentHeight > 0 && chromeHeight > 0 ? .height(contentHeight + chromeHeight) : .medium
    }

    /// The plan's payments for the user: the ones they make first.
    private var payments: [Payment] {
        let plan = SettleUpPlan(balances: group.balances ?? [:]).transfers(involving: uid)
        let money = { (minor: Int64) in Money(minorUnits: minor, currencyCode: group.currencyCode) }
        return plan.paying.map { Payment(other: $0.to, isPaying: true, amount: money($0.amountMinor)) }
            + plan.receiving.map { Payment(other: $0.from, isPaying: false, amount: money($0.amountMinor)) }
    }

    private var selected: Payment? {
        payments.first { $0.id == (selectedID ?? preselected) } ?? payments.first
    }

    /// Every receiver's details laid over each other, only the selected one showing: the stack
    /// is as tall as the tallest, so picking someone else crossfades the details without the
    /// sheet changing height.
    @ViewBuilder
    private var details: some View {
        let receivers = payments.filter(\.isPaying)
        if !receivers.isEmpty {
            ZStack(alignment: .topLeading) {
                ForEach(receivers) { payment in
                    let isShown = payment.id == selected?.id
                    SettlePaymentDetails(methods: paymentMethods.map { $0[payment.other] ?? [] }, amount: payment.amount)
                        .opacity(isShown ? 1 : 0)
                        .allowsHitTesting(isShown)
                        .accessibilityHidden(!isShown)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: selected?.id)
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(payments) { payment in
                // A tap rather than a Button: a plain button dims the row while it's pressed,
                // which reads as a flash, not as picking it.
                row(payment, isSelected: payment.id == selected?.id)
                    .onTapGesture { selectedID = payment.id }
                    .accessibilityAddTraits(payments.count > 1 ? .isButton : [])
                    .accessibilityAddTraits(payments.count > 1 && payment.id == selected?.id ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private func row(_ payment: Payment, isSelected: Bool) -> some View {
        let name = BillText.name(of: payment.other, in: group)
        return HStack(spacing: 14) {
            AvatarView(BillText.avatar(of: payment.other, in: group), size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name)
                    .lineLimit(1)
                Text(verbatim: payment.isPaying
                    ? String(localized: "You pay them", comment: "Settle up: under someone the user should pay.")
                    : String(localized: "Pays you", comment: "Settle up: under someone who should pay the user."))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 8)
            Text(verbatim: payment.amount.formatted())
                .font(.body.weight(.semibold))
                .monospacedDigit()
            // Nothing to choose between with one.
            if payments.count > 1 {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? .white : .white.opacity(0.35))
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .contentShape(.rect)
    }

    private func actions(for payment: Payment) -> some View {
        HStack(spacing: 12) {
            if !payment.isPaying {
                // Beside the primary, not instead of it: recording money in is still one tap.
                Button {
                    onRemind(payment.other, payment.amount)
                    dismiss()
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
            Button {
                onRecord(payment.isPaying ? uid : payment.other, payment.isPaying ? payment.other : uid, payment.amount)
                dismiss()
            } label: {
                payment.isPaying
                    ? Text("Mark as paid", comment: "Settle up: button that records the user's payment.")
                    : Text("Mark as received", comment: "Settle up: button that records money the user got.")
            }
            .buttonStyle(.squabblePrimary)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
    }
}
