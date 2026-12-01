import SwiftUI

/// A bill in the chat: the user's side of it large, who paid what under it, and who shares it.
/// On the right when the user added it, like their messages, and in runs with them: the
/// last of a run has a tail and, for someone else's, the adder's avatar beside it. Tapping
/// opens its details.
struct BillCard: View {
    let bill: Bill
    let group: SquabbleGroup
    let myUID: String?
    let startsRun: Bool
    let endsRun: Bool
    let onOpen: () -> Void

    /// Circles at most, as on Revolut: past that the last one counts the rest ("+3").
    private static let maxAvatars = 5
    private static let shareAvatarSize: CGFloat = 24
    /// Matches `ChatMessageRow`'s, so cards line up with the messages around them.
    private static let avatarSize: CGFloat = 32

    var body: some View {
        if bill.isDeleted {
            deleted
        } else {
            HStack(alignment: .bottom, spacing: 8) {
                if isMine {
                    Spacer(minLength: 56)
                } else if endsRun {
                    AvatarView(BillText.avatar(of: bill.createdBy, in: group), size: Self.avatarSize)
                } else {
                    Color.clear.frame(width: Self.avatarSize, height: 1)
                }
                Button(action: onOpen) { card }
                    .buttonStyle(.plain)
                if !isMine { Spacer(minLength: 56) }
            }
            .padding(.top, startsRun ? 8 : 0)
        }
    }

    private var shape: ChatBubbleShape {
        ChatBubbleShape(tail: endsRun ? (isMine ? .trailing : .leading) : .none)
    }

    private var isMine: Bool { bill.createdBy == myUID }

    private var side: BillSide { BillSide(bill: bill, uid: myUID) }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Not a Label: it keeps the icon on the first line when a long name wraps.
            HStack(spacing: 6) {
                Image(systemName: "arrow.trianglehead.branch")
                    .accessibilityHidden(true)
                Text(verbatim: side.title(in: group))
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.12), in: .capsule)
            // Revolut's chip sits closer to the corner than the text: 8 pt in, not 12.
            .padding(.leading, -4)
            Text(verbatim: side.amount.formatted())
                .font(.system(.title, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            paid
            .font(.subheadline)
            .multilineTextAlignment(.leading)
            HStack(alignment: .bottom) {
                avatars
                Spacer(minLength: 24)
                time
            }
        }
        .foregroundStyle(.white)
        .padding(ChatBubble.contentInsets)
        .background(.white.opacity(isMine ? 0.2 : 0.1), in: shape)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }

    private var paid: Text {
        bill.paidBy == myUID
            ? Text("You paid \(bill.total.formatted()) · \(bill.title)", comment: "Bill in the chat: the user paid; the total, and what for.")
            : Text(
                "\(BillText.name(of: bill.paidBy, in: group)) paid \(bill.total.formatted()) · \(bill.title)",
                comment: "Bill in the chat: who paid, the total, and what for."
            )
    }

    private var deletedText: Text {
        bill.updatedBy == myUID
            ? Text("You deleted “\(bill.title)”", comment: "Chat: line in place of a bill the user deleted; its title.")
            : Text(
                "\(BillText.name(of: bill.updatedBy, in: group)) deleted “\(bill.title)”",
                comment: "Chat: line in place of a deleted bill; who deleted it, then its title."
            )
    }

    private var avatars: some View {
        let people = group.members.keys.filter { (bill.shares[$0] ?? 0) != 0 }.sorted()
        let overflows = people.count > Self.maxAvatars
        let shown = people.prefix(overflows ? Self.maxAvatars - 1 : Self.maxAvatars)
        return HStack(spacing: -7) {
            ForEach(shown, id: \.self) { uid in
                AvatarView(BillText.avatar(of: uid, in: group), size: Self.shareAvatarSize)
            }
            if overflows {
                Text(verbatim: "+\(people.count - shown.count)")
                    .font(.system(size: 10, weight: .bold))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .frame(width: Self.shareAvatarSize, height: Self.shareAvatarSize)
                    .background(Color.reactionChip, in: .circle)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var time: some View {
        if bill.isPending {
            Image(systemName: "clock")
                .font(ChatBubble.timeFont)
                .foregroundStyle(.white.opacity(0.6))
                .accessibilityLabel(Text("Not sent yet", comment: "Chat: VoiceOver label for a message still waiting for a connection."))
        } else {
            Text(verbatim: (bill.createdAt ?? .now).formatted(date: .omitted, time: .shortened))
                .font(ChatBubble.timeFont)
                .foregroundStyle(.white.opacity(0.6))
        }
    }

    private var deleted: some View {
        deletedText
        .font(.footnote)
        .foregroundStyle(.white.opacity(0.6))
        .multilineTextAlignment(.center)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }
}
