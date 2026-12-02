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

    var body: some View {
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
