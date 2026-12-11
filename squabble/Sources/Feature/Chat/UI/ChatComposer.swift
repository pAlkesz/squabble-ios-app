import SwiftUI

/// The bottom of a squabble's chat: Add a bill on the left (the app's main action, kept in
/// thumb reach), the message field, and send once there's something to send. Settle up sits at
/// the right while the user owes or is owed, and steps aside while they type, so Send has the
/// room. A reply being written shows above it.
struct ChatComposer: View {
    @Binding var text: String
    /// A message or a bill.
    let replyingTo: ChatReply?
    /// The quoted message's author, or nil when it's the user's own.
    let replyAuthorName: String?
    var isFocused: FocusState<Bool>.Binding
    let onCancelReply: () -> Void
    let onSend: () -> Void
    let onAddBill: () -> Void
    /// Where the bill form zooms out of (the + button), and the settle-up sheet (its button).
    let addBillTransition: Namespace.ID
    var showsSettleUp = false
    var onSettleUp: () -> Void = {}
    /// Starts a bill from a photographed receipt.
    var onScanReceipt: (() -> Void)?

    static let addBillSource = "addBill"
    static let settleUpSource = "settleUp"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let replyingTo {
                replyBanner(replyingTo)
                    .transition(.opacity.combined(with: .offset(y: 16)).combined(with: .scale(0.96, anchor: .bottom)))
            }
            HStack(alignment: .bottom, spacing: 10) {
                Button(action: onAddBill) {
                    Image(systemName: "plus")
                        .font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                // A rounded rect as round as the button: the only clip shape it takes.
                .matchedTransitionSource(id: ChatComposer.addBillSource, in: addBillTransition) { source in
                    source.clipShape(RoundedRectangle(cornerRadius: 22))
                }
                .accessibilityLabel(Text("Add a bill", comment: "Squabble page: button at the bottom that adds a bill."))

                if let onScanReceipt, !isFocused.wrappedValue {
                    Button(action: onScanReceipt) {
                        Image(systemName: "doc.viewfinder")
                            .font(.title3.weight(.semibold))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel(Text("Scan a receipt", comment: "Receipt scan: title of the sheet, and the button that opens it."))
                    .transition(.scale(0.8, anchor: .leading).combined(with: .opacity))
                }

                HStack(alignment: .bottom, spacing: 8) {
                    TextField(
                        "Message",
                        text: $text,
                        prompt: Text("Type a message…", comment: "Chat: placeholder in the message field.")
                            .foregroundStyle(.white.opacity(0.55)),
                        axis: .vertical
                    )
                    .lineLimit(1...5)
                    .focused(isFocused)
                    .padding(.vertical, 11)
                    if canSend {
                        Button(action: onSend) {
                            Image(systemName: "arrow.up")
                                .font(.body.weight(.bold))
                                .foregroundStyle(Color.backdropDeep)
                                .frame(width: 32, height: 32)
                                .background(.white, in: .circle)
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 6)
                        .accessibilityLabel(Text("Send", comment: "Chat: VoiceOver label for the send button."))
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, canSend ? 6 : 16)
                .frame(minHeight: 44)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))

                if isSettleUpShown {
                    Button(action: onSettleUp) {
                        Text("Settle up", comment: "Settle up: the composer's button and the title of its sheet.")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 16)
                            .frame(height: 44)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .matchedTransitionSource(id: ChatComposer.settleUpSource, in: addBillTransition) { source in
                        source.clipShape(RoundedRectangle(cornerRadius: 22))
                    }
                    .transition(.scale(0.8, anchor: .trailing).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.2), value: canSend)
            .animation(.snappy(duration: 0.25), value: isSettleUpShown)
            .animation(.snappy(duration: 0.25), value: isFocused.wrappedValue)
        }
        // Also set by the page, which animates the list with it; a tap on ✕ reached here unanimated.
        .animation(.snappy(duration: 0.3), value: replyingTo?.messageID)
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var isSettleUpShown: Bool {
        showsSettleUp && !canSend && !isFocused.wrappedValue
    }

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var replyTitle: Text {
        if let replyAuthorName {
            Text("Replying to \(replyAuthorName)", comment: "Chat: above the message field while writing a reply; the argument is the author's name.")
        } else {
            Text("Replying to yourself", comment: "Chat: above the message field while writing a reply to the user's own message.")
        }
    }

    private func replyBanner(_ reply: ChatReply) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrowshape.turn.up.left.fill")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
            VStack(alignment: .leading, spacing: 1) {
                replyTitle
                    .font(.caption.weight(.semibold))
                Text(verbatim: reply.preview)
                    .font(.caption)
                    .lineLimit(1)
                    .foregroundStyle(.white.opacity(0.7))
            }
            Spacer(minLength: 0)
            Button(action: onCancelReply) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.white.opacity(0.6))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Cancel reply", comment: "Chat: VoiceOver label for the button that stops replying."))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .rect(cornerRadius: SquabbleMetrics.bubbleCornerRadius))
    }
}
