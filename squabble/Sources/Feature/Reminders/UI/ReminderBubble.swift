import SwiftUI

/// A reminder as a chat bubble, laid out like a payment's: a pill that escalates ("Friendly
/// reminder", "Final notice"), the amount large, the cheeky line, who owes whom, and their
/// avatars with an arrow the way the money is owed. Shared by
/// the chat's `ChatCardRow`, the copy the long-press menu lifts, and a reply's quote.
struct ReminderBubble: View {
    let reminder: Reminder
    let group: SquabbleGroup
    let myUID: String?
    let hasTail: Bool
    /// Room added under the content, for a quote that a reply's bubble overlaps.
    var extraBottom: CGFloat = 0
    /// Off in a reply's quote, which shows no time, like a quoted message.
    var showsTime = true
    /// As a reply's quote: an outline, no fill.
    var isQuote = false
    /// The open bill a claim nudge is about, while it's loaded.
    var bill: Bill?

    var body: some View {
        Group {
            if reminder.claimNudge != nil {
                claims
            } else {
                debt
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

    /// A nudge to claim items: the pill, the line naming who hasn't said, and their avatars.
    private var claims: some View {
        VStack(alignment: .leading, spacing: 8) {
            pill(ReminderText.claimsPill, symbol: "hand.raised.fill")
            Text(verbatim: ReminderText.claimsLine(reminder, bill: bill, in: group))
                .multilineTextAlignment(.leading)
            HStack(alignment: .bottom) {
                HStack(spacing: -8) {
                    ForEach((reminder.claimNudge?.people ?? []).prefix(5), id: \.self) { uid in
                        AvatarView(BillText.avatar(of: uid, in: group), size: 24)
                            .overlay { Circle().strokeBorder(Color.backdropDeep, lineWidth: 1.5) }
                    }
                }
                .accessibilityHidden(true)
                Spacer(minLength: 24)
                if showsTime { time }
            }
        }
    }

    private func pill(_ text: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(Color.onboardingAmber)
                .accessibilityHidden(true)
            Text(verbatim: text)
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.white.opacity(0.12), in: .capsule)
        // Like the bill's chip: closer to the corner than the text.
        .padding(.leading, -4)
    }

    private var debt: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: reminder.level >= 2 ? "bell.badge.fill" : "bell.fill")
                    .foregroundStyle(Color.onboardingAmber)
                    .accessibilityHidden(true)
                Text(verbatim: ReminderText.pill(reminder))
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.12), in: .capsule)
            // Like the bill's chip: closer to the corner than the text.
            .padding(.leading, -4)
            Text(verbatim: reminder.amount.formatted())
                .font(.system(.title, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(verbatim: ReminderText.line(reminder, in: group))
                .multilineTextAlignment(.leading)
            Text(verbatim: ReminderText.owes(reminder, in: group, me: myUID))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
            HStack(alignment: .bottom) {
                // The way the money is owed: from whoever owes to whoever sent it.
                TransferAvatars(from: reminder.to, to: reminder.createdBy, group: group)
                Spacer(minLength: 24)
                if showsTime { time }
            }
        }
    }

    var shape: ChatBubbleShape {
        ChatBubbleShape(tail: hasTail ? (isMine ? .trailing : .leading) : .none)
    }

    private var isMine: Bool { reminder.createdBy == myUID }

    @ViewBuilder
    private var time: some View {
        if reminder.isPending {
            Image(systemName: "clock")
                .font(ChatBubble.timeFont)
                .foregroundStyle(.white.opacity(0.6))
                .accessibilityLabel(Text("Not sent yet", comment: "Chat: VoiceOver label for a message still waiting for a connection."))
        } else {
            Text(verbatim: (reminder.createdAt ?? .now).formatted(date: .omitted, time: .shortened))
                .font(ChatBubble.timeFont)
                .foregroundStyle(.white.opacity(0.6))
        }
    }
}
