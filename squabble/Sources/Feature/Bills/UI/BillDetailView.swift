import SwiftUI

/// Opened from a bill in the chat, laid out like Revolut's: the total, what it was for and
/// when, chips to delete or edit it (any member may), and everyone's part with what it means
/// for them. Edit pushes the bill form inside this sheet and comes back here once saved.
struct BillDetailView: View {
    let bill: Bill
    let group: SquabbleGroup
    let uid: String
    let onSave: (Bill) -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDelete = false
    @State private var isEditing = false
    /// A guess until the first layout.
    @State private var contentHeight: CGFloat = 360

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if !group.isArchived { actions }
                    people
                    footer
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
            .navigationDestination(isPresented: $isEditing) {
                BillFormView(draft: BillDraft(editing: bill, in: group), group: group, uid: uid, isPushed: true) { edited, _ in
                    onSave(edited)
                    isEditing = false
                }
            }
        }
        .tint(.white)
        // As tall as the bill needs (a big squabble's scrolls at full height); the form needs
        // the whole sheet for its pad and keyboard.
        .presentationDetents(isEditing ? [.large] : [.height(contentHeight + Self.chromeHeight), .large])
    }

    /// The bar above the bill.
    private static let chromeHeight: CGFloat = 70

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: bill.total.formatted())
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(verbatim: bill.title)
                    .font(.title3.weight(.medium))
                Text(verbatim: when)
                    .foregroundStyle(.white.opacity(0.6))
                if let conversion {
                    Text(verbatim: conversion)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            Spacer(minLength: 8)
            billIcon
        }
    }

    /// The day it's for and the time it was added, like "Nov 25, 10:26".
    private var when: String {
        let day = BillText.day(bill.date)
        guard let createdAt = bill.createdAt else { return day }
        return day + ", " + createdAt.formatted(date: .omitted, time: .shortened)
    }

    /// The split page's bill icon, with who paid on its corner.
    private var billIcon: some View {
        Image(systemName: "list.bullet.rectangle.portrait.fill")
            .font(.title2)
            .foregroundStyle(Color.accent)
            .frame(width: 56, height: 56)
            .background(Color.accent.opacity(0.18), in: .circle)
            .overlay(alignment: .bottomTrailing) {
                AvatarView(BillText.avatar(of: bill.paidBy, in: group), size: 22)
                    .padding(2)
                    .background(Color.backdropDeep, in: .circle)
                    .offset(x: 4, y: 4)
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Paid by \(BillText.nameInPhrase(of: bill.paidBy, in: group, me: uid))", comment: "Bill details: who paid, for VoiceOver, on the bill's icon."))
    }

    /// For a bill in another currency: what it counts as in the squabble's, at its day's rate.
    private var conversion: String? {
        guard bill.currencyCode != group.currencyCode else { return nil }
        guard let converted = bill.conversion, converted.currencyCode == group.currencyCode else {
            return String(localized: "Converting to \(group.currencyCode)…", comment: "Bill details: a bill in another currency the server hasn't converted yet; the squabble's currency.")
        }
        return String(localized: "Counts as \(converted.total.formatted()) in this squabble", comment: "Bill details: a bill in another currency, converted at its day's rate; the converted total.")
    }

    // MARK: - Actions

    private var actions: some View {
        HStack(spacing: 10) {
            chip(
                Text("Delete", comment: "Deletes something: a message, a bill, or a message that was never sent."),
                systemImage: "trash"
            ) {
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
            chip(Text("Edit", comment: "Bill details: button that opens the form."), systemImage: "pencil") {
                isEditing = true
            }
        }
    }

    private func chip(_ title: Text, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { title } icon: { Image(systemName: systemImage) }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    // MARK: - People

    private var people: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("People in split · \(sharers.count)", comment: "Bill details: heading over everyone's part; how many share the bill.")
                .font(.title3.weight(.semibold))
            VStack(spacing: 0) {
                ForEach(sharers, id: \.self) { person in
                    row(person)
                }
            }
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }

    /// The payer first, then the user, then the others in the members' order.
    private var sharers: [String] {
        let people = Set(bill.shares.filter { $0.value != 0 }.keys).union([bill.paidBy])
        return people.sorted { lhs, rhs in
            let left = rank(lhs), right = rank(rhs)
            return left != right ? left < right : lhs < rhs
        }
    }

    private func rank(_ person: String) -> Int {
        if person == bill.paidBy { return -2 }
        if person == uid { return -1 }
        return group.memberIds.firstIndex(of: person) ?? .max
    }

    private func row(_ person: String) -> some View {
        let relation = relation(of: person)
        return HStack(spacing: 14) {
            AvatarView(BillText.avatar(of: person, in: group), size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: BillText.name(of: person, in: group, me: uid))
                    .lineLimit(1)
                Text(verbatim: relation.text)
                    .font(.subheadline)
                    .foregroundStyle(relation.color)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(verbatim: bill.share(of: person).formatted())
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .accessibilityElement(children: .combine)
    }

    /// What someone's part means, in the user's terms: green when it's owed to them, red when
    /// they owe it, quiet when it's between others.
    private func relation(of person: String) -> (text: String, color: Color) {
        let quiet = Color.white.opacity(0.6)
        if person == bill.paidBy {
            return (String(localized: "Paid \(bill.total.formatted())", comment: "Bill split: under the person who paid; the total."), quiet)
        }
        if bill.paidBy == uid {
            return (String(localized: "Owes you", comment: "Bill split: under someone who owes the user for this bill."), Color.backdropTop)
        }
        let payer = BillText.name(of: bill.paidBy, in: group, me: uid)
        if person == uid {
            return (String(localized: "You owe \(payer)", comment: "Bill split: under the user, who owes the payer; the payer's name."), Color.balanceRedTop)
        }
        return (String(localized: "Owes \(payer)", comment: "Bill split: under someone who owes the payer; the payer's name."), quiet)
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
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
        .padding(.horizontal, 4)
    }

    private static func time(_ date: Date?) -> String {
        (date ?? .now).formatted(date: .abbreviated, time: .shortened)
    }
}
