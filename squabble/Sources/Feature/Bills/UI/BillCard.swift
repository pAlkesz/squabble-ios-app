import SwiftUI

/// A bill in the chat (`BillBubble`), on the right when the user added it, like their messages,
/// and in runs with them: the last of a run has a tail and, for someone else's, the adder's
/// avatar beside it. Tapping opens its details; a long press opens the message menu over it
/// (reactions and Reply), and its reactions hang off its corner like a message's.
struct BillCard: View {
    let bill: Bill
    let group: SquabbleGroup
    let myUID: String?
    let startsRun: Bool
    let endsRun: Bool
    /// The long-press menu is showing this bill.
    var isLifted = false
    let onOpen: () -> Void
    var onOpenMenu: (ChatMessageRow.FrameBox) -> Void = { _ in }
    var onShowReactions: () -> Void = {}

    /// The card's latest frame, kept out of SwiftUI state, as a message row keeps its bubble's.
    @State private var cardFrame = ChatMessageRow.FrameBox()

    /// Matches `ChatMessageRow`'s, so cards line up with the messages around them.
    private static let avatarSize: CGFloat = 32

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isMine {
                Spacer(minLength: 56)
            } else if endsRun {
                AvatarView(BillText.avatar(of: bill.createdBy, in: group), size: Self.avatarSize)
            } else {
                Color.clear.frame(width: Self.avatarSize, height: 1)
            }
            bubble
            if !isMine { Spacer(minLength: 56) }
        }
        .padding(.top, startsRun ? 8 : 0)
        // Below the row rather than the card, so the avatar stays level with the card.
        .padding(.bottom, ChatReactionPill.space(for: bill.reactions))
    }

    private var isMine: Bool { bill.createdBy == myUID }

    @ViewBuilder
    private var bubble: some View {
        let card = BillBubble(bill: bill, group: group, myUID: myUID, hasTail: endsRun)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cardFrame.rect = $0 }
        if bill.isDeleted {
            card
        } else {
            // A tap and a long press, as on a message: a button would also open the details as
            // the long press lets go.
            card
                .onTapGesture(perform: onOpen)
                .onLongPressGesture(minimumDuration: 0.3) { onOpenMenu(cardFrame) }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, onOpen)
                .reactionPill(reactions: bill.reactions, reservesSpace: false, onTap: onShowReactions)
                // The menu shows an exact copy in its place while it's open.
                .opacity(isLifted ? 0 : 1)
                .accessibilityAction(named: Text("React or reply", comment: "Chat: VoiceOver action on a message that opens its menu of reactions and actions.")) {
                    onOpenMenu(cardFrame)
                }
        }
    }
}
