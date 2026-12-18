import SwiftUI
import UIKit

/// The long-press menu over a message, laid out like Messenger's: the page blurred, a large
/// reaction bar of glass above the message (its + opens `EmojiPickerSheet` for any emoji), the
/// message where it was, and its actions on glass below. The bar and the actions grow out of
/// the message as they fade in, and shrink back into it before anything they lead to happens.
/// The three move as a block only as far as it takes to fit on screen. Tapping outside closes it.
/// A message the server refused gets no reactions, only Try again and Delete. A bill gets the
/// reactions and Reply; the rest of what can be done with it is on its details.
struct ChatMessageMenu<Lifted: View>: View {
    let reactions: [String: String]
    let isFailed: Bool
    /// What Copy copies. Nil for a bill: no Copy, Delete or Report.
    let copyText: String?
    /// The message's bubble or the bill's card, exactly as in the list.
    let lifted: Lifted
    /// The bubble's frame on screen when the menu opened.
    let anchor: CGRect
    /// Where the original is now: the list can move underneath (the keyboard going away).
    let currentAnchor: () -> CGRect
    let isMine: Bool
    let myReaction: String?
    /// The page shows either this copy or the original, switched in one update: the bubbles are
    /// see-through, so both at once would brighten the message for a moment.
    let showsCopy: Bool
    /// Each runs once the menu has animated away.
    let onReact: (String) -> Void
    let onReply: () -> Void
    /// Set on a bill the user may challenge (docs/specs/games.md): Challenge beside Reply.
    var onChallenge: (() -> Void)?
    let onCopy: () -> Void
    let onDelete: () -> Void
    let onReport: (ChatReport) -> Void
    /// Sends a refused message again.
    let onRetry: () -> Void
    /// Once the copy is on screen, so the original can be hidden behind it.
    let onShown: () -> Void
    let onClose: () -> Void

    /// Re-read on closing, so the copy lands back on the original.
    @State private var closingAnchor: CGRect?
    @State private var contentSize: CGSize = .zero
    @State private var barHeight: CGFloat = 0
    @State private var isShown = false
    @State private var isPickingEmoji = false
    @State private var isReporting = false
    /// Sent once the report sheet is gone, so the menu closes after it rather than under it.
    @State private var report: ChatReport?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static var spacing: CGFloat { 10 }
    private static var margin: CGFloat { 12 }

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let frame = (closingAnchor ?? anchor).offsetBy(dx: -origin.x, dy: -origin.y)
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .overlay(Color.black.opacity(0.3))
                    .ignoresSafeArea()
                    .opacity(isShown ? 1 : 0)
                    .onTapGesture { close(then: onClose) }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(Text("Close", comment: "Chat menu: VoiceOver label for the blurred background, which closes the menu."))
                content(bubbleWidth: frame.width, maxBubbleHeight: proxy.size.height * 0.45)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { contentSize = $0 }
                    .offset(position(for: frame, in: proxy.size))
                    .opacity(contentSize == .zero ? 0 : 1)
            }
        }
        .sheet(isPresented: $isPickingEmoji) {
            EmojiPickerSheet(selected: myReaction) { emoji in
                isPickingEmoji = false
                close { onReact(emoji) }
            }
        }
        // From the menu itself, like the emoji picker: a sheet can't open until the menu's
        // full-screen cover is gone, which left a noticeable pause after tapping Report.
        .sheet(isPresented: $isReporting, onDismiss: {
            guard let report else { return }
            self.report = nil
            close { onReport(report) }
        }) {
            ChatReportSheet { report = $0 }
        }
        .onAppear {
            onShown()
            withAnimation(.spring(duration: 0.32, bounce: 0.22)) { isShown = true }
        }
    }

    /// Animates the bar and actions back into the message, and the message back onto the
    /// original, then hands over.
    private func close(then next: @escaping () -> Void) {
        closingAnchor = currentAnchor()
        withAnimation(.easeIn(duration: 0.2)) {
            isShown = false
        } completion: {
            next()
        }
    }

    /// Where the block's top-left goes. Shown, it's kept inside the screen; hidden (opening and
    /// closing), the bubble sits exactly on the original, so it glides between the two rather
    /// than jumping.
    private func position(for frame: CGRect, in size: CGSize) -> CGSize {
        let x = isMine ? frame.maxX - contentSize.width : frame.minX
        let y = isFailed ? frame.minY : frame.minY - barHeight - Self.spacing
        guard isShown else { return CGSize(width: x, height: y) }
        let maxX = size.width - Self.margin - contentSize.width
        let maxY = size.height - Self.margin - contentSize.height
        return CGSize(
            width: min(max(x, Self.margin), max(maxX, Self.margin)),
            height: min(max(y, Self.margin), max(maxY, Self.margin))
        )
    }

    private func content(bubbleWidth: CGFloat, maxBubbleHeight: CGFloat) -> some View {
        VStack(alignment: isMine ? .trailing : .leading, spacing: Self.spacing) {
            if !isFailed {
                reactionBar
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
                    .modifier(Emerge(isShown: isShown, anchor: isMine ? .bottomTrailing : .bottomLeading, reduceMotion: reduceMotion))
            }
            // The same bubble as in the list, never faded or scaled, so it reads as the message
            // itself staying put while the page dims around it.
            lifted
                .frame(width: bubbleWidth, alignment: isMine ? .trailing : .leading)
                .frame(maxHeight: maxBubbleHeight, alignment: .top)
                // A long message is cut off at the bottom; the tail still reaches past the side.
                .mask { Rectangle().padding(.horizontal, -ChatBubbleShape.tailWidth) }
                .reactionPill(reactions: reactions)
                .opacity(showsCopy ? 1 : 0)
                .allowsHitTesting(false)
            actions
                .modifier(Emerge(isShown: isShown, anchor: isMine ? .topTrailing : .topLeading, reduceMotion: reduceMotion))
        }
        .fixedSize()
    }

    private var reactionBar: some View {
        HStack(spacing: 4) {
            ForEach(ChatMessage.quickReactions, id: \.self) { emoji in
                Button {
                    close { onReact(emoji) }
                } label: {
                    Text(verbatim: emoji)
                        .font(.system(size: 30))
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(emoji == myReaction ? 0.25 : 0), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(emoji == myReaction ? .isSelected : [])
            }
            Button {
                isPickingEmoji = true
            } label: {
                Image(systemName: "plus")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.15), in: .circle)
                    .padding(2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("More emoji", comment: "Chat menu: VoiceOver label for the + at the end of the reaction bar, which opens every emoji."))
        }
        .padding(6)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    /// Laid out like an iOS menu: the symbol first, then the title, and no dividers.
    @ViewBuilder
    private var actions: some View {
        if isFailed {
            actionList {
                action(Text("Try again", comment: "Button that retries something that failed: loading, sending, making a link."), systemImage: "arrow.clockwise") {
                    close(then: onRetry)
                }
                action(Text("Delete", comment: "Deletes something: a message, a bill, or a message that was never sent."), systemImage: "trash", isDestructive: true) {
                    close(then: onDelete)
                }
            }
        } else {
            sentActions
        }
    }

    private func actionList(@ViewBuilder _ rows: () -> some View) -> some View {
        VStack(spacing: 0, content: rows)
            .padding(.vertical, 8)
            .frame(width: 250)
            .glassEffect(.regular, in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private var sentActions: some View {
        actionList {
            action(Text("Reply", comment: "Chat: action that replies to a message, in the long-press menu and for VoiceOver."), systemImage: "arrowshape.turn.up.left") {
                close(then: onReply)
            }
            if let onChallenge {
                action(Text("Challenge", comment: "Challenge: the long-press action on a bill that starts a duel with its payer, and the duel sheet's title."), image: Image(.crossedSwords)) {
                    close(then: onChallenge)
                }
            }
            if let copyText {
                action(Text("Copy", comment: "Chat: long-press action that copies a message's text."), systemImage: "doc.on.doc") {
                    // SwiftUI has no pasteboard API of its own.
                    UIPasteboard.general.string = copyText
                    close(then: onCopy)
                }
            }
            if copyText == nil {
                EmptyView()
            } else if isMine {
                action(Text("Delete", comment: "Deletes something: a message, a bill, or a message that was never sent."), systemImage: "trash", isDestructive: true) {
                    close(then: onDelete)
                }
            } else {
                action(Text("Report", comment: "Chat: long-press action that reports someone else's message."), systemImage: "exclamationmark.bubble") {
                    isReporting = true
                }
            }
        }
    }

    private func action(_ title: Text, systemImage: String, isDestructive: Bool = false, perform: @escaping () -> Void) -> some View {
        action(title, image: Image(systemName: systemImage), isDestructive: isDestructive, perform: perform)
    }

    private func action(_ title: Text, image: Image, isDestructive: Bool = false, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 14) {
                image
                    .frame(width: 24)
                title
                Spacer(minLength: 0)
            }
            .font(.body)
            .foregroundStyle(isDestructive ? Color.red : .white)
            .padding(.horizontal, 20)
            .padding(.vertical, 11)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// Grows out of the message's edge as it fades in; with Reduce Motion, only fades.
    private struct Emerge: ViewModifier {
        let isShown: Bool
        let anchor: UnitPoint
        let reduceMotion: Bool

        func body(content: Content) -> some View {
            content
                .scaleEffect(isShown || reduceMotion ? 1 : 0.3, anchor: anchor)
                .opacity(isShown ? 1 : 0)
        }
    }
}
