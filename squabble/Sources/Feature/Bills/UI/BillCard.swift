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
    @State private var didLongPress = false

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
        // The menu may take the touch, so the button never sees the long press end.
        .onChange(of: isLifted) { _, lifted in
            if !lifted { didLongPress = false }
        }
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
            // A button, not a tap gesture: with a tap gesture the scroll view waited on it through
            // the reply swipe, and every scroll that started on a bill stalled for a moment. The
            // long press runs alongside, and the button skips the tap that ends it.
            Button {
                if didLongPress {
                    didLongPress = false
                } else {
                    onOpen()
                }
            } label: {
                card
            }
            .buttonStyle(.plain)
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.3).onEnded { _ in
                didLongPress = true
                onOpenMenu(cardFrame)
            })
                .reactionPill(reactions: bill.reactions, reservesSpace: false, onTap: onShowReactions)
                // The menu shows an exact copy in its place while it's open.
                .opacity(isLifted ? 0 : 1)
                .accessibilityAction(named: Text("React or reply", comment: "Chat: VoiceOver action on a message that opens its menu of reactions and actions.")) {
                    onOpenMenu(cardFrame)
                }
        }
    }
}
