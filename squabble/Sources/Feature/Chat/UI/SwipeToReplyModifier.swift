import SwiftUI

/// Swiping a message towards the middle of the screen replies to it, as in Messenger: others'
/// to the right, the user's own to the left. The row follows the finger and a reply arrow grows
/// in the gap it leaves; past `threshold` the arrow fills and the phone ticks, and letting go
/// there starts the reply. Then, or short of it, the row springs back. Also a VoiceOver action.
struct SwipeToReplyModifier: ViewModifier {
    let isMine: Bool
    let isEnabled: Bool
    let onReply: () -> Void

    @State private var distance: CGFloat = 0
    @State private var isArmed = false

    private static let threshold: CGFloat = 60
    private static let arrowSize: CGFloat = 30

    func body(content: Content) -> some View {
        if isEnabled {
            content
                .offset(x: isMine ? -distance : distance)
                .background(alignment: isMine ? .trailing : .leading) { arrow }
                .gesture(ReplySwipeGesture(direction: isMine ? .leading : .trailing, onChange: follow, onEnd: release))
                .sensoryFeedback(.impact(weight: .light), trigger: isArmed) { _, armed in armed }
                .accessibilityAction(named: Text("Reply", comment: "Chat: action that replies to a message, in the long-press menu and for VoiceOver.")) {
                    onReply()
                }
        } else {
            content
        }
    }

    /// Centred in the gap the row leaves, fading and growing in until the swipe would count.
    private var arrow: some View {
        let progress = min(distance / Self.threshold, 1)
        return Image(systemName: "arrowshape.turn.up.left.fill")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white.opacity(isArmed ? 1 : 0.8))
            .frame(width: Self.arrowSize, height: Self.arrowSize)
            .background(.white.opacity(isArmed ? 0.28 : 0.14), in: .circle)
            .scaleEffect(0.5 + 0.5 * progress)
            .opacity(progress)
            .frame(width: max(distance, Self.arrowSize))
            .animation(.snappy(duration: 0.2), value: isArmed)
            .accessibilityHidden(true)
    }

    private func follow(_ translation: CGFloat) {
        // Beyond the threshold it drags with resistance, so it can't be pulled across the screen.
        let threshold = Self.threshold
        distance = translation <= threshold ? translation : threshold + (translation - threshold) * 0.25
        isArmed = translation >= threshold
    }

    private func release(_ isCompleted: Bool) {
        let replies = isCompleted && isArmed
        withAnimation(.spring(duration: 0.35, bounce: 0.25)) {
            distance = 0
            isArmed = false
        }
        if replies { onReply() }
    }
}

extension View {
    func swipeToReply(isMine: Bool, isEnabled: Bool = true, onReply: @escaping () -> Void) -> some View {
        modifier(SwipeToReplyModifier(isMine: isMine, isEnabled: isEnabled, onReply: onReply))
    }
}
