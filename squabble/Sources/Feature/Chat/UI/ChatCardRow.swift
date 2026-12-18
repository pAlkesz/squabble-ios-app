import SwiftUI

/// A bill or a payment in the chat, as a bubble on the right when the user added it, like their
/// messages, and in runs with them: the last of a run has a tail and, for someone else's, the
/// adder's avatar beside it. Tapping opens its details; a long press opens the message menu over
/// it (reactions and Reply), and its reactions hang off its corner like a message's. A deleted
/// one is only its line: no taps, no menu.
struct ChatCardRow<Bubble: View>: View {
    let avatar: Avatar
    let isMine: Bool
    let isDeleted: Bool
    let reactions: [String: String]
    let startsRun: Bool
    /// The long-press menu is showing this card.
    var isLifted = false
    let onOpen: () -> Void
    var onOpenMenu: (ChatMessageRow.FrameBox) -> Void = { _ in }
    var onShowReactions: () -> Void = {}
    /// With a tail when it ends its run, which also puts the avatar beside it.
    let endsRun: Bool
    /// A small tappable sign on the card's top corner (a challenge's crossed swords), with its own tap.
    var badge: ChatCardBadge?
    @ViewBuilder let bubble: () -> Bubble

    /// The card's latest frame, kept out of SwiftUI state, as a message row keeps its bubble's.
    @State private var cardFrame = ChatMessageRow.FrameBox()
    @State private var didLongPress = false

    /// Matches `ChatMessageRow`'s, so cards line up with the messages around them.
    private static var avatarSize: CGFloat { 32 }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isMine {
                Spacer(minLength: 56)
            } else if endsRun {
                AvatarView(avatar, size: Self.avatarSize)
            } else {
                Color.clear.frame(width: Self.avatarSize, height: 1)
            }
            card
            if !isMine { Spacer(minLength: 56) }
        }
        .padding(.top, startsRun ? 8 : 0)
        // The menu may take the touch, so the button never sees the long press end.
        .onChange(of: isLifted) { _, lifted in
            if !lifted { didLongPress = false }
        }
        // Below the row rather than the card, so the avatar stays level with the card.
        .padding(.bottom, ChatReactionPill.space(for: reactions))
    }

    @ViewBuilder
    private var card: some View {
        let measured = bubble()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cardFrame.rect = $0 }
        if isDeleted {
            measured
        } else {
            // A button, not a tap gesture: with a tap gesture the scroll view waited on it through
            // the reply swipe, and every scroll that started on a card stalled for a moment. The
            // long press runs alongside, and the button skips the tap that ends it.
            Button {
                if didLongPress {
                    didLongPress = false
                } else {
                    onOpen()
                }
            } label: {
                measured
            }
            .buttonStyle(.plain)
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.3).onEnded { _ in
                didLongPress = true
                onOpenMenu(cardFrame)
            })
            .reactionPill(reactions: reactions, reservesSpace: false, onTap: onShowReactions)
            .overlay(alignment: .topTrailing) {
                if let badge {
                    ChatCardBadgeView(badge: badge)
                        .offset(x: 8, y: -10)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.snappy, value: badge?.id)
            // The menu shows an exact copy in its place while it's open.
            .opacity(isLifted ? 0 : 1)
            .accessibilityAction(named: Text("React or reply", comment: "Chat: VoiceOver action on a message that opens its menu of reactions and actions.")) {
                onOpenMenu(cardFrame)
            }
        }
    }
}
