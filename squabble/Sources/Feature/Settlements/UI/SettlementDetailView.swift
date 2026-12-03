import SwiftUI

/// Opened from a payment in the chat, laid out like a bill's details: the amount, who paid whom
/// and when, a Delete chip (any member may, at any time; a payment is never edited, so a wrong
/// one is deleted and recorded again), then the two people with an arrow from payer to receiver,
/// as in the chat. The sheet is as tall as that.
struct SettlementDetailView: View {
    let settlement: Settlement
    let group: SquabbleGroup
    let uid: String
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDelete = false
    @State private var contentHeight: CGFloat = 0
    @State private var chromeHeight: CGFloat = 0
    @State private var detent: PresentationDetent = .medium

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if !group.isArchived && !group.isClosed(chapter: settlement.chapter) { deleteChip }
                    people
                }
                .padding([.horizontal, .top], 16)
                // The home indicator's room is below this already.
                .padding(.bottom, 4)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            // Only the nav bar: below the content is the home indicator, which the sheet keeps clear.
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { chromeHeight = $0 }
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
        .presentationDetents([fitted, .large], selection: $detent)
        .onChange(of: fitted) { old, new in
            guard detent == old || detent == .medium else { return }
            detent = new
        }
    }

    private var fitted: PresentationDetent {
        contentHeight > 0 && chromeHeight > 0 ? .height(contentHeight + chromeHeight) : .medium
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
        HStack(alignment: .top, spacing: 8) {
            person(settlement.from)
            Image(systemName: "arrow.right")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(height: 64)
                .accessibilityHidden(true)
            person(settlement.to)
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: SettlementText.who(paid: settlement, in: group, me: uid)))
    }

    private func person(_ member: String) -> some View {
        VStack(spacing: 8) {
            AvatarView(BillText.avatar(of: member, in: group), size: 64)
            Text(verbatim: BillText.name(of: member, in: group, me: uid))
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity)
    }
}
