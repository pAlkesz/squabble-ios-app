import FactoryKit
import SwiftUI

/// Settle up with one person across every squabble the two share (docs/specs/people.md,
/// "Settle up with them"): each squabble's payment with them, at its plan's amount, as a list
/// with the first picked. Marking one records it in its own squabble and moves on to the next,
/// so the money stays exact and there's no payment across squabbles; the sheet closes after the
/// last. The list is what was owed when it opened: the balances move as payments land, and the
/// rows shouldn't move with them.
struct PersonSettleUpSheet: View {
    let person: Person
    let uid: String
    let onRemind: (_ groupID: String, _ amount: Money) -> Void
    let onRecord: (_ groupID: String, _ from: String, _ to: String, _ amount: Money) -> Void

    @Environment(GroupsStore.self) private var groups
    @Environment(\.dismiss) private var dismiss
    @Injected(\.groupPaymentRepository) private var paymentCopies
    @State private var payments: [Payment]
    @State private var selectedID: String?
    @State private var done: Set<String> = []
    @State private var reminded: Set<String> = []
    /// The selected squabble's copy of their details; `nil` until it answers.
    @State private var methods: [PaymentMethod]?

    struct Payment: Identifiable, Hashable {
        let groupID: String
        /// The user pays them; otherwise they pay the user.
        let isPaying: Bool
        let amount: Money

        var id: String { groupID }
    }

    init(person: Person, shares: [PersonStanding.Share], uid: String, onRemind: @escaping (String, Money) -> Void, onRecord: @escaping (String, String, String, Money) -> Void) {
        self.person = person
        self.uid = uid
        self.onRemind = onRemind
        self.onRecord = onRecord
        let payments = shares
            .filter { $0.amount.minorUnits != 0 }
            // What the user pays first, as on a squabble's own sheet.
            .sorted { ($0.amount.minorUnits < 0 ? 0 : 1) < ($1.amount.minorUnits < 0 ? 0 : 1) }
            .map { Payment(groupID: $0.groupID, isPaying: $0.amount.minorUnits < 0, amount: Money(minorUnits: abs($0.amount.minorUnits), currencyCode: $0.amount.currencyCode)) }
        _payments = State(initialValue: payments)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    list
                    if let selected, selected.isPaying, !done.contains(selected.id) {
                        SettlePaymentDetails(methods: methods, amount: selected.amount)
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
            .navigationTitle(Text("Settle up with \(person.displayName)", comment: "Person page: title of the sheet that settles up with them across squabbles; their name."))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .safeAreaBar(edge: .bottom) {
                if let selected, !done.contains(selected.id) { actions(for: selected) }
            }
        }
        .tint(.white)
        .presentationDetents([.medium, .large])
        .sensoryFeedback(.selection, trigger: selectedID)
        .sensoryFeedback(.success, trigger: done.count)
        .task(id: selected?.groupID) { await observeMethods() }
    }

    private var selected: Payment? {
        payments.first { $0.id == selectedID } ?? payments.first { !done.contains($0.id) }
    }

    private func observeMethods() async {
        methods = nil
        guard let selected, selected.isPaying else { return }
        do {
            for try await copies in paymentCopies.paymentMethods(in: selected.groupID) {
                methods = copies[person.id] ?? []
            }
        } catch {
            guard !Task.isCancelled else { return }
            AppLog.error(error, "Payment details listener failed")
            methods = methods ?? []
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(payments) { payment in
                row(payment, isSelected: payment.id == selected?.id)
                    .onTapGesture {
                        guard !done.contains(payment.id) else { return }
                        selectedID = payment.id
                    }
                    .accessibilityAddTraits(payments.count > 1 ? .isButton : [])
                    .accessibilityAddTraits(payment.id == selected?.id ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private func row(_ payment: Payment, isSelected: Bool) -> some View {
        let isDone = done.contains(payment.id)
        let group = groups.group(id: payment.groupID)
        return HStack(spacing: 14) {
            if let group {
                SquabbleImageView(group.image, size: 44)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: group?.name ?? "")
                    .lineLimit(1)
                Group {
                    if isDone {
                        Text("Recorded", comment: "Person settle-up: under a squabble whose payment the user just marked.")
                    } else if payment.isPaying {
                        Text("You pay them", comment: "Settle up: under someone the user should pay.")
                    } else {
                        Text("Pays you", comment: "Settle up: under someone who should pay the user.")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 8)
            Text(verbatim: payment.amount.formatted())
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .strikethrough(isDone)
            Image(systemName: isDone ? "checkmark.seal.fill" : isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isDone || isSelected ? .white : .white.opacity(0.35))
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)
        }
        .opacity(isDone ? 0.55 : 1)
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .contentShape(.rect)
        .animation(.snappy, value: isDone)
    }

    private func actions(for payment: Payment) -> some View {
        HStack(spacing: 12) {
            if !payment.isPaying {
                Button {
                    onRemind(payment.groupID, payment.amount)
                    reminded.insert(payment.id)
                } label: {
                    Label {
                        reminded.contains(payment.id)
                            ? Text("Nudged", comment: "Person settle-up: the Remind button once the reminder has gone.")
                            : Text("Remind", comment: "Settle up: button that sends the person who owes a cheeky reminder in the chat.")
                    } icon: {
                        Image(systemName: reminded.contains(payment.id) ? "checkmark" : "bell.fill")
                    }
                    .font(.headline)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 50)
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .disabled(reminded.contains(payment.id))
                .accessibilityHint(Text("Sends them a nudge in the chat", comment: "Settle up: VoiceOver hint on Remind."))
            }
            Button {
                record(payment)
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

    private func record(_ payment: Payment) {
        onRecord(payment.groupID, payment.isPaying ? uid : person.id, payment.isPaying ? person.id : uid, payment.amount)
        withAnimation(.snappy) {
            done.insert(payment.id)
            selectedID = nil
        }
        guard payments.allSatisfy({ done.contains($0.id) }) else { return }
        Task {
            // Long enough to see the last one tick off.
            try? await Task.sleep(for: .milliseconds(600))
            dismiss()
        }
    }
}
