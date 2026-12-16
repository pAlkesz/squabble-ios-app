import SwiftUI

/// A bill as a chat bubble: the user's side of it large, who paid what under it, who shares it
/// and when. Shared by the chat's `ChatCardRow` and the copy the long-press menu lifts.
/// A deleted bill is a quiet line inside the bubble, like a deleted message.
struct BillBubble: View {
    let bill: Bill
    let group: SquabbleGroup
    let myUID: String?
    let hasTail: Bool
    /// Room added under the content, for a quote that a reply's bubble overlaps.
    var extraBottom: CGFloat = 0
    /// Off in a reply's quote, which shows no time, like a quoted message.
    var showsTime = true
    /// As a reply's quote: an outline, no fill.
    var isQuote = false

    /// Circles at most, as on Revolut: past that the last one counts the rest ("+3").
    private static let maxAvatars = 5
    private static let avatarSize: CGFloat = 24

    var body: some View {
        Group {
            if bill.isDeleted {
                deleted
            } else if bill.isOpen {
                openCard
            } else {
                card
            }
        }
        .foregroundStyle(.white)
        .padding(ChatBubble.contentInsets)
        .padding(.bottom, extraBottom)
        .background(.white.opacity(isQuote ? 0 : ChatBubble.fill(isMine: isMine)), in: shape)
        .overlay {
            if isQuote { shape.stroke(.white.opacity(ChatBubble.quoteStroke), lineWidth: 1) }
        }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }

    var shape: ChatBubbleShape {
        ChatBubbleShape(tail: hasTail ? (isMine ? .trailing : .leading) : .none)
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
                if showsTime { time }
            }
        }
    }

    /// Still being claimed (docs/specs/claiming.md): a call to pick, the reader's share so far, and
    /// how much of the receipt has someone.
    private var openCard: some View {
        let claimed = bill.claimedItemCount
        let hasAnswered = myUID.map { bill.claims[$0] != nil } ?? false
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "hand.tap.fill")
                    .accessibilityHidden(true)
                hasAnswered
                    ? Text("Up for grabs", comment: "Open bill in the chat: the pill once the user has picked what they had.")
                    : Text("Pick what you had", comment: "Open bill in the chat: the pill asking the user to claim their items.")
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.accent.opacity(hasAnswered ? 0.25 : 0.6), in: .capsule)
            .padding(.leading, -4)
            Text(verbatim: openAmount.formatted())
                .font(.system(.title, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            openSideText
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
            paid
                .font(.subheadline)
                .multilineTextAlignment(.leading)
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: Double(claimed), total: Double(max(bill.items.count, 1)))
                    .tint(Color.accent)
                Text("\(claimed) of \(bill.items.count) items claimed", comment: "Open bill in the chat: how many of its items someone has claimed, out of all of them.")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.7))
            }
            HStack(alignment: .bottom) {
                avatars
                Spacer(minLength: 24)
                if showsTime { time }
            }
        }
    }

    /// The reader's part so far: what they owe, or, for the payer, what's been claimed off them.
    private var openAmount: Money {
        guard let myUID else { return bill.total }
        let effect = bill.effect(on: myUID).minorUnits
        return Money(minorUnits: abs(effect) == 0 && bill.paidBy == myUID ? bill.totalMinor : abs(effect), currencyCode: bill.currencyCode)
    }

    private var openSideText: Text {
        guard let myUID else { return Text(verbatim: "") }
        if bill.paidBy == myUID {
            let lent = bill.effect(on: myUID).minorUnits
            return lent > 0
                ? Text("Claimed off you so far", comment: "Open bill in the chat, for the payer: the amount above is what others have claimed so far.")
                : Text("Nobody else has claimed anything yet", comment: "Open bill in the chat, for the payer: the amount above is the whole bill, still all theirs.")
        }
        return bill.claims[myUID] == nil
            ? Text("Your share so far: nothing. Suspicious.", comment: "Open bill in the chat: the user hasn't claimed anything yet; the amount above is zero.")
            : Text("Your share so far", comment: "Open bill in the chat: the amount above is what the user's claims come to.")
    }

    /// Like a deleted message: the line in italics, quiet, with the time in its corner.
    private var deleted: some View {
        Text.joined(deletedText.italic(), Text(verbatim: "   " + timeText).font(ChatBubble.timeFont).foregroundStyle(.clear))
            .font(.body)
            .foregroundStyle(.white.opacity(0.6))
            .overlay(alignment: .bottomTrailing) { time }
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
                AvatarView(BillText.avatar(of: uid, in: group), size: Self.avatarSize)
            }
            if overflows {
                Text(verbatim: "+\(people.count - shown.count)")
                    .font(.system(size: 10, weight: .bold))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .frame(width: Self.avatarSize, height: Self.avatarSize)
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
            Text(verbatim: timeText)
                .font(ChatBubble.timeFont)
                .foregroundStyle(.white.opacity(0.6))
        }
    }

    private var timeText: String {
        (bill.createdAt ?? .now).formatted(date: .omitted, time: .shortened)
    }
}
