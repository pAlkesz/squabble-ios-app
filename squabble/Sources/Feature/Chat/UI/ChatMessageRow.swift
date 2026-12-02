import SwiftUI

/// One message in the chat: a bubble on the right for the user's own, on the left with the
/// author's avatar for everyone else's. Long press opens `ChatMessageMenu` over it (reactions,
/// reply, copy, delete or report); a tap does nothing.
struct ChatMessageRow: View {
    let message: ChatMessage
    let author: GroupMember?
    let replyAuthorName: String?
    /// The bill a reply answers, when it answers a loaded one; see `ChatReplyHeader`.
    var quotedBill: Bill?
    var quotedSettlement: Settlement?
    var quotedReminder: Reminder?
    var group: SquabbleGroup?
    let isMine: Bool
    let startsRun: Bool
    let endsRun: Bool
    let showsName: Bool
    /// The long-press menu is showing this message.
    let isLifted: Bool
    let myUID: String?
    /// With the bubble's frame on screen, kept current, so the menu can open over it and
    /// return to wherever it is when it closes.
    let onOpenMenu: (FrameBox) -> Void
    let onShowReactions: () -> Void
    let onShowQuoted: (String) -> Void
    /// The delete confirmation, which points at the bubble itself.
    var isConfirmingDelete: Binding<Bool> = .constant(false)
    var onConfirmDelete: () -> Void = {}

    /// The bubble's latest frame, kept out of SwiftUI state: it changes on every scroll, and
    /// only matters at the moment of a long press.
    @State private var bubbleFrame = FrameBox()

    private static let avatarSize: CGFloat = 32
    /// Below a refused message's "Not sent" line, so it reads as part of the message above
    /// rather than of the next one.
    private static let unsentGap: CGFloat = 10

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isMine {
                Spacer(minLength: 56)
            } else if endsRun {
                AvatarView(author?.avatar ?? .preset(.default(for: message.authorID)), size: Self.avatarSize)
            } else {
                Color.clear.frame(width: Self.avatarSize, height: 1)
            }
            VStack(alignment: isMine ? .trailing : .leading, spacing: 0) {
                if let reply = message.replyTo, !message.isDeleted {
                    ChatReplyHeader(
                        reply: reply,
                        authorID: message.authorID,
                        authorName: Self.name(of: author),
                        quotedName: replyAuthorName ?? Self.name(of: nil),
                        myUID: myUID,
                        isMine: isMine,
                        quotedBill: quotedBill,
                        quotedSettlement: quotedSettlement,
                        quotedReminder: quotedReminder,
                        group: group,
                        onShowQuoted: onShowQuoted
                    )
                }
                bubble
                    // On the bubble's bottom-right corner whoever wrote it, as in Messenger.
                    .reactionPill(for: message, reservesSpace: false, onTap: onShowReactions)
                    // The menu shows an exact copy in its place while it's open.
                    .opacity(isLifted ? 0 : 1)
                if message.wasRefused {
                    ChatUnsentLabel(failedAt: message.failedAt, isSending: message.isPending)
                        .padding(.top, 4)
                }
            }
            // The bubble cuts away the quote it overlaps, and nothing beyond this row.
            .compositingGroup()
            .modifier(OpensMenuOnTap(isActive: message.isFailed) { onOpenMenu(bubbleFrame) })
            if !isMine {
                Spacer(minLength: 56)
            }
        }
        .padding(.top, startsRun ? 8 : 0)
        // Below the row rather than the bubble, so the avatar stays level with the bubble.
        .padding(.bottom, ChatReactionPill.space(for: message) + (message.wasRefused ? Self.unsentGap : 0))
    }

    /// A refused message and its "Not sent" line open the menu on a tap as well, as one item:
    /// people expect to tap what's wrong.
    private struct OpensMenuOnTap: ViewModifier {
        let isActive: Bool
        let open: () -> Void

        func body(content: Content) -> some View {
            if isActive {
                content
                    .contentShape(.rect)
                    .onTapGesture(perform: open)
                    .accessibilityAddTraits(.isButton)
            } else {
                content
            }
        }
    }

    private var bubble: some View {
        ChatBubble(
            message: message,
            authorName: Self.showsNameInBubble(message, isMine: isMine, showsName: showsName) ? Self.name(of: author) : nil,
            isMine: isMine,
            hasTail: endsRun,
            erasesBehind: message.replyTo != nil
        )
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { bubbleFrame.rect = $0 }
        // On the bubble, so it points at it rather than the whole row with its reply above.
        .confirmationDialog(
            Text("Delete this message?", comment: "Chat: title of the delete confirmation."),
            isPresented: isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button(role: .destructive, action: onConfirmDelete) {
                Text("Delete for everyone", comment: "Chat: confirms deleting a message.")
            }
        } message: {
            Text("Everyone will see that a message was deleted, just not what it said.", comment: "Chat: explanation in the delete confirmation.")
        }
        .onLongPressGesture(minimumDuration: 0.3) {
            guard !message.isDeleted else { return }
            onOpenMenu(bubbleFrame)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("React or reply", comment: "Chat: VoiceOver action on a message that opens its menu of reactions and actions.")) {
            guard !message.isDeleted else { return }
            onOpenMenu(bubbleFrame)
        }
    }

    /// The name inside the bubble starts someone's run, but a reply's caption already says who.
    static func showsNameInBubble(_ message: ChatMessage, isMine: Bool, showsName: Bool) -> Bool {
        !isMine && showsName && (message.replyTo == nil || message.isDeleted)
    }

    static func name(of member: GroupMember?) -> String {
        guard let member, !member.isDeleted, !member.displayName.isEmpty else {
            return String(localized: "Deleted member", comment: "Chat and squabble pages: name shown for someone who deleted their account.")
        }
        return member.displayName
    }

    /// A plain reference, so writing to it never redraws anything.
    final class FrameBox {
        var rect: CGRect = .zero
    }
}
