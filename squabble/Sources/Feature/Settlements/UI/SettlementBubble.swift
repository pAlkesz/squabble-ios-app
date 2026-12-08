import SwiftUI

/// A payment as a chat bubble, like Revolut's: a "Marked as paid" pill, the amount large, then
/// who paid whom, their avatars with an arrow from payer to receiver, and when. Shared by the chat's `ChatCardRow`, the copy the long-press menu
/// lifts, and a reply's quote. A deleted one is a quiet line inside the bubble, like a deleted
/// message.
struct SettlementBubble: View {
    let settlement: Settlement
    let group: SquabbleGroup
    let myUID: String?
    let hasTail: Bool
    /// Room added under the content, for a quote that a reply's bubble overlaps.
    var extraBottom: CGFloat = 0
    /// Off in a reply's quote, which shows no time, like a quoted message.
    var showsTime = true
    /// As a reply's quote: an outline, no fill.
    var isQuote = false

    var body: some View {
        Group {
            if settlement.isDeleted {
                deleted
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

    private var isMine: Bool { settlement.createdBy == myUID }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.backdropTop)
                    .accessibilityHidden(true)
                Text("Marked as paid", comment: "Payment in the chat: the pill on a recorded payment.")
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.12), in: .capsule)
            // Like the bill's chip: closer to the corner than the text.
            .padding(.leading, -4)
            Text(verbatim: settlement.amount.formatted())
                .font(.system(.title, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(verbatim: SettlementText.who(paid: settlement, in: group, me: myUID))
                .font(.subheadline)
                .multilineTextAlignment(.leading)
            HStack(alignment: .bottom) {
                TransferAvatars(from: settlement.from, to: settlement.to, group: group)
                Spacer(minLength: 24)
                if showsTime { time }
            }
        }
    }

    /// Like a deleted message: the line in italics, quiet, with the time in its corner.
    private var deleted: some View {
        Text.joined(
            Text(verbatim: SettlementText.deleted(settlement, in: group, me: myUID)).italic(),
            Text(verbatim: "   " + timeText).font(ChatBubble.timeFont).foregroundStyle(.clear)
        )
            .font(.body)
            .foregroundStyle(.white.opacity(0.6))
            .overlay(alignment: .bottomTrailing) { time }
    }

    @ViewBuilder
    private var time: some View {
        if settlement.isPending {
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
        (settlement.createdAt ?? .now).formatted(date: .omitted, time: .shortened)
    }
}
