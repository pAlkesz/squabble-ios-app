import SwiftUI

/// Under a message the server refused, inside its row: says so. Together with the message it
/// opens the message's menu, with Try again and Delete. Fades and drops in as the refusal
/// comes back, but not when the row is merely drawn again later (scrolled back into view).
struct ChatUnsentLabel: View {
    let failedAt: Date?

    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let freshFor: TimeInterval = 1

    var body: some View {
        Label {
            Text("Not sent. Tap to try again.", comment: "Chat: under a message the server refused; tapping it offers to send it again or delete it.")
        } icon: {
            Image(systemName: "exclamationmark.circle.fill")
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.red)
        .padding(.horizontal, 6)
        .opacity(isShown ? 1 : 0)
        .offset(y: isShown || reduceMotion ? 0 : -8)
        .onAppear {
            guard let failedAt, Date.now.timeIntervalSince(failedAt) < Self.freshFor else {
                isShown = true
                return
            }
            withAnimation(.snappy(duration: 0.3).delay(0.05)) { isShown = true }
        }
    }
}
