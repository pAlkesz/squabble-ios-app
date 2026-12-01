import SwiftUI

/// Opened from a payment in the chat, laid out like a bill's details: the amount, who paid whom
/// and when, a Delete chip (any member may, at any time; a payment is never edited, so a wrong
/// one is deleted and recorded again), then the two people with what it did for each.
struct SettlementDetailView: View {
    let settlement: Settlement
    let group: SquabbleGroup
    let uid: String
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if !group.isArchived { deleteChip }
                    people
                }
                .padding(16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
            .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
            .foregroundStyle(.white)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .tint(.white)
        .presentationDetents([.medium, .large])
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: settlement.amount.formatted())
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(verbatim: SettlementText.who(paid: settlement, in: group, me: uid))
                Text(verbatim: when)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 8)
            Image(systemName: "checkmark")
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.accent)
                .frame(width: 56, height: 56)
                .background(Color.accent.opacity(0.18), in: .circle)
                .accessibilityHidden(true)
        }
    }

    /// The day and the time it was recorded, like "Today, 10:26".
    private var when: String {
        let day = BillText.day(settlement.date)
        guard let createdAt = settlement.createdAt else { return day }
        return day + ", " + createdAt.formatted(date: .omitted, time: .shortened)
    }

    private var deleteChip: some View {
        Button {
            isConfirmingDelete = true
        } label: {
            Label {
                Text("Delete", comment: "Deletes something: a message, a bill, or a message that was never sent.")
            } icon: {
                Image(systemName: "trash")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.white, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .confirmationDialog(
            Text("Delete this payment?", comment: "Payment details: title of the delete confirmation."),
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                dismiss()
                onDelete()
            } label: {
                Text("Delete for everyone", comment: "Chat: confirms deleting a message.")
            }
        } message: {
            Text("The debt comes back, and everyone will see it was you.", comment: "Payment details: explanation in the delete confirmation.")
        }
    }

    private var people: some View {
        VStack(spacing: 0) {
            row(settlement.from, detail: String(localized: "Paid \(settlement.amount.formatted())", comment: "Bill split: under the person who paid; the total."))
            row(settlement.to, detail: String(localized: "Received \(settlement.amount.formatted())", comment: "Payment details: under the person who was paid back; the amount."))
        }
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private func row(_ person: String, detail: String) -> some View {
        HStack(spacing: 14) {
            AvatarView(BillText.avatar(of: person, in: group), size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: BillText.name(of: person, in: group, me: uid))
                    .lineLimit(1)
                Text(verbatim: detail)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .accessibilityElement(children: .combine)
    }
}
