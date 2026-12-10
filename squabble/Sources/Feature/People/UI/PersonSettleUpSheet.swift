import FactoryKit
import SwiftUI

/// Settle up with one person across every squabble the two share (docs/specs/people.md,
/// "Settle up with them"): each squabble's payment with them, at its plan's amount, in two
/// sections, what the user pays and what they pay the user. Several on one side can be picked at
/// once, for one transfer; the whole first side starts picked. Marking them records a payment in
/// each one's own squabble, so the money stays exact and there's no payment across squabbles;
/// the sheet closes after the last. Never both sides at once: netting them would be a payment
/// across squabbles. The list is what was owed when it opened: the balances move as payments
/// land, and the rows shouldn't move with them.
struct PersonSettleUpSheet: View {
    let person: Person
    let uid: String
    let onRemind: (_ groupID: String, _ amount: Money) -> Void
    let onRecord: (_ groupID: String, _ from: String, _ to: String, _ amount: Money) -> Void

    @Environment(GroupsStore.self) private var groups
    @Environment(\.dismiss) private var dismiss
    @Injected(\.groupPaymentRepository) private var paymentCopies
    @State private var payments: [Payment]
    @State private var selectedIDs: Set<String>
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
        _selectedIDs = State(initialValue: Self.firstSide(of: payments, without: []))
    }

    /// The unrecorded payments on the first side that has any left.
    private static func firstSide(of payments: [Payment], without done: Set<String>) -> Set<String> {
        let left = payments.filter { !done.contains($0.id) }
        guard let side = left.first?.isPaying else { return [] }
        return Set(left.filter { $0.isPaying == side }.map(\.id))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !paying.isEmpty {
                        section(paying, isPaying: true)
                    }
                    // Under what's being paid, not below the other side, and kept while their side
                    // is picked: still handy, and the sheet doesn't jump as the pick changes.
                    if paying.contains(where: { !done.contains($0.id) }) {
                        let total = Self.total(of: selected.filter(\.isPaying))
                        SettlePaymentDetails(methods: methods, amount: total.count == 1 ? total.first : nil)
                    }
                    if !receiving.isEmpty {
                        section(receiving, isPaying: false)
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
                if !selected.isEmpty { actions(for: selected) }
            }
        }
        .tint(.white)
        .presentationDetents([.medium, .large])
        .sensoryFeedback(.selection, trigger: selectedIDs)
        .sensoryFeedback(.success, trigger: done.count)
        .task(id: detailsGroupID) { await observeMethods() }
    }

    private var paying: [Payment] { payments.filter(\.isPaying) }
    private var receiving: [Payment] { payments.filter { !$0.isPaying } }

    /// In the list's order.
    private var selected: [Payment] {
        payments.filter { selectedIDs.contains($0.id) && !done.contains($0.id) }
    }

    /// Their details are the same in every squabble; any copy of one the user pays will do.
    private var detailsGroupID: String? {
        paying.first?.groupID
    }

    /// Per currency, as the squabbles can each keep their own; never converted.
    private static func total(of payments: [Payment]) -> [Money] {
        Dictionary(grouping: payments, by: \.amount.currencyCode)
            .map { code, payments in Money(minorUnits: payments.reduce(0) { $0 + $1.amount.minorUnits }, currencyCode: code) }
            .sorted { $0.currencyCode < $1.currencyCode }
    }

    private static func totalText(of payments: [Payment]) -> String {
        total(of: payments).map { $0.formatted() }.joined(separator: " + ")
    }

    private var firstName: String {
        person.displayName.split(separator: " ").first.map(String.init) ?? person.displayName
    }

    private func observeMethods() async {
        methods = nil
        guard let groupID = detailsGroupID else { return }
        do {
            for try await copies in paymentCopies.paymentMethods(in: groupID) {
                methods = copies[person.id] ?? []
            }
        } catch {
            guard !Task.isCancelled else { return }
            AppLog.error(error, "Payment details listener failed")
            methods = methods ?? []
        }
    }

    private func section(_ payments: [Payment], isPaying: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Group {
                    if isPaying {
                        Text("You pay \(firstName)", comment: "Person settle-up: header over the squabbles where the user pays the person; their first name.")
                    } else {
                        Text("\(firstName) pays you", comment: "Person settle-up: header over the squabbles where the person pays the user; their first name.")
                    }
                }
                .textCase(.uppercase)
                Spacer(minLength: 8)
                Text(verbatim: Self.totalText(of: payments))
                    .monospacedDigit()
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(isPaying ? Color.balanceRedTop : Color.backdropTop)
            .padding(.horizontal, 16)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(payments) { payment in
                    row(payment, isSelected: selectedIDs.contains(payment.id))
                        .onTapGesture { toggle(payment) }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAddTraits(selectedIDs.contains(payment.id) ? .isSelected : [])
                }
            }
            .padding(.vertical, 6)
            .background {
                // A wash of the side's colour, as the People tiles have.
                RoundedRectangle(cornerRadius: SquabbleMetrics.cornerRadius)
                    .fill(.white.opacity(0.06))
                    .overlay {
                        RoundedRectangle(cornerRadius: SquabbleMetrics.cornerRadius)
                            .fill(LinearGradient(
                                colors: [(isPaying ? Color.balanceRedHigh : Color.accent).opacity(0.3), .clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ))
                    }
            }
        }
    }

    /// Picks within a side; a row on the other side starts a new pick there.
    private func toggle(_ payment: Payment) {
        guard !done.contains(payment.id) else { return }
        if selected.first.map({ $0.isPaying != payment.isPaying }) ?? false {
            selectedIDs = [payment.id]
        } else if selectedIDs.contains(payment.id) {
            selectedIDs.remove(payment.id)
        } else {
            selectedIDs.insert(payment.id)
        }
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
                    } else if let date = groups.group(id: payment.groupID)?.updatedAt {
                        Text(verbatim: ActivityDate.text(for: date))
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

    private func actions(for payments: [Payment]) -> some View {
        let isPaying = payments.first?.isPaying ?? true
        let unreminded = payments.filter { !reminded.contains($0.id) }
        return VStack(spacing: 10) {
            if payments.count > 1 {
                Text("Together: \(Self.totalText(of: payments))", comment: "Person settle-up: over the buttons when several are picked; what they add up to.")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.8))
                    .contentTransition(.numericText())
            }
            HStack(spacing: 12) {
                if !isPaying {
                    Button {
                        for payment in unreminded {
                            onRemind(payment.groupID, payment.amount)
                            reminded.insert(payment.id)
                        }
                    } label: {
                        Label {
                            unreminded.isEmpty
                                ? Text("Nudged", comment: "Person settle-up: the Remind button once the reminder has gone.")
                                : Text("Remind", comment: "Settle up: button that sends the person who owes a cheeky reminder in the chat.")
                        } icon: {
                            Image(systemName: unreminded.isEmpty ? "checkmark" : "bell.fill")
                        }
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 50)
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .disabled(unreminded.isEmpty)
                    .accessibilityHint(Text("Sends them a nudge in the chat", comment: "Settle up: VoiceOver hint on Remind."))
                }
                Button {
                    record(payments)
                } label: {
                    switch (isPaying, payments.count) {
                    case (true, 1):
                        Text("Mark as paid", comment: "Settle up: button that records the user's payment.")
                    case (true, let count):
                        Text("Mark \(count) as paid", comment: "Person settle-up: records the user's payment in each of the picked squabbles; how many.")
                    case (false, 1):
                        Text("Mark as received", comment: "Settle up: button that records money the user got.")
                    case (false, let count):
                        Text("Mark \(count) as received", comment: "Person settle-up: records the person's payment in each of the picked squabbles; how many.")
                    }
                }
                .buttonStyle(.squabblePrimary)
            }
        }
        .animation(.snappy, value: payments.count > 1)
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
    }

    private func record(_ payments: [Payment]) {
        for payment in payments {
            onRecord(payment.groupID, payment.isPaying ? uid : person.id, payment.isPaying ? person.id : uid, payment.amount)
        }
        withAnimation(.snappy) {
            done.formUnion(payments.map(\.id))
            selectedIDs = Self.firstSide(of: self.payments, without: done)
        }
        guard self.payments.allSatisfy({ done.contains($0.id) }) else { return }
        Task {
            // Long enough to see the last ones tick off.
            try? await Task.sleep(for: .milliseconds(600))
            dismiss()
        }
    }
}
