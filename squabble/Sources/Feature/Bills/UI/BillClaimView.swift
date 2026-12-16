import SwiftUI

/// An open bill, opened from the chat (docs/specs/claiming.md): the items, where a tap claims
/// one for the reader or lets it go, what everyone comes to so far, and "I had nothing". The
/// payer picks anyone in the people strip, to claim for them. Nudging the others, closing early
/// and deleting are in the bar's menu.
struct BillClaimView: View {
    let bill: Bill
    let group: SquabbleGroup
    let uid: String
    /// Someone's whole list of items.
    let onClaim: (_ itemIDs: Set<String>, _ uid: String) -> Void
    /// False when the nudge didn't go out.
    let onNudge: (_ people: [String]) -> Bool
    let onClose: () -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pickedClaimer: String?
    @State private var stripScroll = ScrollPosition(idType: String.self)
    @State private var isConfirmingClose = false
    @State private var isConfirmingDelete = false
    @State private var toast: SquabbleToast?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    if canClaimForOthers {
                        BillClaimStrip(
                            group: group, me: uid, people: people, items: draft.items,
                            selected: Binding(get: { claimer }, set: { pickedClaimer = $0 }),
                            position: $stripScroll
                        )
                        .padding(.horizontal, -16)
                    }
                    BillItemsSplit(draft: claimBinding, group: group, me: uid, people: people, selected: claimer, isClaiming: true)
                        .allowsHitTesting(isEditable)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
            .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
            .foregroundStyle(.white)
            .navigationTitle(Text(verbatim: bill.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                if isEditable {
                    ToolbarItem(placement: .primaryAction) { menu }
                }
            }
            // Before the bar, so the toast sits above it rather than over it.
            .squabbleToast($toast)
            .safeAreaBar(edge: .bottom) {
                if isEditable { bottomBar }
            }
            .confirmationDialog(
                Text("Close it now?", comment: "Open bill: title of the confirmation before closing it early."),
                isPresented: $isConfirmingClose,
                titleVisibility: .visible
            ) {
                Button {
                    onClose()
                    dismiss()
                } label: {
                    Text("Close the bill", comment: "Open bill: confirms closing it early.")
                }
            } message: {
                Text("Anything nobody claimed stays on \(BillText.nameInPhrase(of: bill.paidBy, in: group, me: uid)). Nobody can claim after this.", comment: "Open bill: explanation in the close confirmation; who paid.")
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
            .sensoryFeedback(.success, trigger: toast?.id) { _, new in new != nil }
        }
        .tint(.white)
        .presentationDetents([.large])
    }

    private var isEditable: Bool { !group.isArchived && !group.isClosed(chapter: bill.chapter) }

    /// The payer may claim for anyone; everyone else only for themselves.
    private var canClaimForOthers: Bool { bill.paidBy == uid }

    /// The user first, then the others, as on the split page; anyone who left but claimed stays.
    private var people: [String] {
        let current = group.currentMembers.map(\.id)
        let others = current.filter { $0 != uid } + bill.claims.keys.filter { !current.contains($0) }.sorted()
        return (current.contains(uid) ? [uid] : []) + others
    }

    private var claimer: String {
        guard canClaimForOthers, let pickedClaimer, people.contains(pickedClaimer) else { return uid }
        return pickedClaimer
    }

    /// The bill as the Items tab shows it, with what's claimed as each item's people.
    private var draft: BillDraft {
        var shown = bill
        shown.items = bill.claimedItems
        return BillDraft(editing: shown, in: group)
    }

    /// A tap changes one person's items; their whole list is written.
    private var claimBinding: Binding<BillDraft> {
        Binding {
            draft
        } set: { new in
            let person = claimer
            let mine = Set(new.items.filter { $0.sharedBy.contains(person) }.map(\.id))
            let before = bill.claims[person]
            guard before != mine else { return }
            onClaim(mine, person)
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: bill.total.formatted())
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text("Paid by \(BillText.nameInPhrase(of: bill.paidBy, in: group, me: uid))", comment: "Bill split: the button that picks who paid; who did.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
            ProgressView(value: Double(bill.claimedItemCount), total: Double(max(bill.items.count, 1)))
                .tint(Color.accent)
                .padding(.top, 6)
            Text(verbatim: progress)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// How far it's got, and who it's waiting for.
    private var progress: String {
        let claimed = String(localized: "\(bill.claimedItemCount) of \(bill.items.count) items claimed", comment: "Open bill in the chat: how many of its items someone has claimed, out of all of them.")
        let waiting = waitingFor
        guard !waiting.isEmpty else { return claimed }
        let names = waiting.map { BillText.nameInPhrase(of: $0, in: group, me: uid) }.formatted(.list(type: .and))
        return claimed + " · " + String(localized: "Waiting for \(names)", comment: "Open bill: who hasn't claimed anything or said they had nothing yet; their names.")
    }

    private var waitingFor: [String] { bill.unanswered(in: group) }

    // MARK: - Actions

    private var menu: some View {
        Menu {
            let others = waitingFor.filter { $0 != uid }
            if !others.isEmpty {
                Button {
                    if onNudge(others) { toast = .nudgeSent }
                } label: {
                    Label {
                        Text("Nudge the stragglers", comment: "Open bill: menu item that asks everyone who hasn't claimed yet, in the chat.")
                    } icon: {
                        Image(systemName: "bell")
                    }
                }
            }
            if uid == bill.paidBy || uid == bill.createdBy {
                Button {
                    isConfirmingClose = true
                } label: {
                    Label {
                        Text("Close the bill", comment: "Open bill: confirms closing it early.")
                    } icon: {
                        Image(systemName: "lock")
                    }
                }
            }
            Button(role: .destructive) {
                isConfirmingDelete = true
            } label: {
                Label {
                    Text("Delete", comment: "Deletes something: a message, a bill, or a message that was never sent.")
                } icon: {
                    Image(systemName: "trash")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(Text("More", comment: "Open bill: VoiceOver label of the bar's menu."))
    }

    /// "I had nothing" until the picked person has an answer, then Done.
    private var bottomBar: some View {
        let hasAnswered = bill.claims[claimer] != nil
        return Button {
            if hasAnswered {
                dismiss()
            } else {
                onClaim([], claimer)
                if claimer == uid { dismiss() }
            }
        } label: {
            if hasAnswered {
                Text("Done", comment: "Open bill: closes the claim page once the user has picked.")
            } else if claimer == uid {
                Text("I had nothing", comment: "Open bill: says the user had none of the items.")
            } else {
                Text("\(BillText.name(of: claimer, in: group)) had nothing", comment: "Open bill, for the payer: says someone else had none of the items; their name.")
            }
        }
        .buttonStyle(.squabblePrimary)
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
    }
}
