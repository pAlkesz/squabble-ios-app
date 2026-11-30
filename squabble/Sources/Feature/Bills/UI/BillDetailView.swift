import SwiftUI

/// Opened from a bill in the chat: what it was, who owes what, and editing or deleting it,
/// which any member may do.
struct BillDetailView: View {
    let bill: Bill
    let group: SquabbleGroup
    let uid: String
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDelete = false
    /// A guess until the first layout.
    @State private var contentHeight: CGFloat = 360

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    shares
                    history
                }
                .padding(16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { contentHeight = $0 }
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
            .safeAreaBar(edge: .bottom) {
                if !group.isArchived { actions }
            }
        }
        .tint(.white)
        // As tall as the bill needs; a big squabble's scrolls at full height.
        .presentationDetents([.height(contentHeight + Self.chromeHeight), .large])
    }

    /// The bar above the bill and the buttons below it.
    private static let chromeHeight: CGFloat = 150

    private var header: some View {
        VStack(spacing: 6) {
            Text(verbatim: bill.title)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(verbatim: bill.total.formatted())
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(
                "Paid by \(BillText.nameInPhrase(of: bill.paidBy, in: group, me: uid)) · \(BillText.day(bill.date))",
                comment: "Bill details: who paid, then the day."
            )
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.7))
            if let conversion {
                Text(verbatim: conversion)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// For a bill in another currency: what it counts as in the squabble's, at its day's rate.
    private var conversion: String? {
        guard bill.currencyCode != group.currencyCode else { return nil }
        guard let converted = bill.conversion, converted.currencyCode == group.currencyCode else {
            return String(localized: "Converting to \(group.currencyCode)…", comment: "Bill details: a bill in another currency the server hasn't converted yet; the squabble's currency.")
        }
        return String(localized: "Counts as \(converted.total.formatted()) in this squabble", comment: "Bill details: a bill in another currency, converted at its day's rate; the converted total.")
    }

    private var shares: some View {
        VStack(spacing: 0) {
            ForEach(bill.shares.filter { $0.value != 0 }.keys.sorted(by: inMemberOrder), id: \.self) { person in
                HStack(spacing: 12) {
                    AvatarView(BillText.avatar(of: person, in: group), size: 36)
                    Text(verbatim: BillText.name(of: person, in: group, me: uid))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(verbatim: bill.share(of: person).formatted())
                        .monospacedDigit()
                        .fontWeight(.semibold)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 54)
            }
        }
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private func inMemberOrder(_ lhs: String, _ rhs: String) -> Bool {
        let left = group.memberIds.firstIndex(of: lhs) ?? .max, right = group.memberIds.firstIndex(of: rhs) ?? .max
        return left == right ? lhs < rhs : left < right
    }

    private var history: some View {
        VStack(spacing: 4) {
            Text(
                "Added by \(BillText.nameInPhrase(of: bill.createdBy, in: group, me: uid)), \(Self.time(bill.createdAt))",
                comment: "Bill details: who added it, then the date and time."
            )
            if bill.isEdited {
                Text(
                    "Edited by \(BillText.nameInPhrase(of: bill.updatedBy, in: group, me: uid)), \(Self.time(bill.updatedAt))",
                    comment: "Bill details: who last edited it, then the date and time."
                )
            }
        }
        .font(.footnote)
        .foregroundStyle(.white.opacity(0.6))
        .multilineTextAlignment(.center)
    }

    private static func time(_ date: Date?) -> String {
        (date ?? .now).formatted(date: .abbreviated, time: .shortened)
    }

    private var actions: some View {
        HStack(spacing: 12) {
            SquabbleGlassButton(title: LocalizedStringResource("Delete", comment: "Deletes something: a message, a bill, or a message that was never sent."), systemImage: "trash") {
                isConfirmingDelete = true
            }
            .confirmationDialog(
                Text("Delete this bill?", comment: "Bill details: title of the delete confirmation."),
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
                Text("Everyone's balance changes, and everyone will see it was you.", comment: "Bill details: explanation in the delete confirmation.")
            }
            SquabbleGlassButton(title: LocalizedStringResource("Edit", comment: "Bill details: button that opens the form."), systemImage: "pencil", kind: .prominent) {
                dismiss()
                onEdit()
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: 560)
    }
}
