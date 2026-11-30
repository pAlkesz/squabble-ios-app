import SwiftUI

/// Over the top of a chat whose live updates broke off with an error: what's shown is what
/// was there, and nothing new will arrive until it listens again.
struct ChatStoppedNotice: View {
    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
                .accessibilityHidden(true)
            Text("The chat stopped updating", comment: "Chat: notice at the top when new messages stopped arriving because of an error.")
                .font(.subheadline.weight(.semibold))
            Button(action: onRetry) {
                Text("Retry", comment: "Chat: button in the notice that the chat stopped updating; listens for messages again.")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.backdropDeep)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.white, in: .capsule)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        // Tinted: plain glass let the messages scrolling under it read through the text.
        .glassEffect(.regular.tint(Color.backdropDeep.opacity(0.7)), in: .capsule)
        .accessibilityElement(children: .combine)
    }
}
