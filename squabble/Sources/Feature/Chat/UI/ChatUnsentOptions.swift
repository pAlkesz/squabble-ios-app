import SwiftUI

/// Makes a refused message and its "Not sent" line one tappable item that opens the options
/// to send it again or throw it away, pointing at the whole item.
struct ChatUnsentOptions: ViewModifier {
    @Binding var isShowing: Bool
    let onRetry: () -> Void
    let onDelete: () -> Void

    func body(content: Content) -> some View {
        content
            .contentShape(.rect)
            .onTapGesture { isShowing = true }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { isShowing = true }
            .confirmationDialog(
                Text("Not sent", comment: "Chat: title of the options for a message the server refused."),
                isPresented: $isShowing,
                titleVisibility: .visible
            ) {
                Button(action: onRetry) {
                    Text("Try again", comment: "Button that retries something that failed: loading, sending, making a link.")
                }
                Button(role: .destructive, action: onDelete) {
                    Text("Delete", comment: "Deletes something: a message, a bill, or a message that was never sent.")
                }
            } message: {
                Text("This one didn't make it to the others. Only you can see it.", comment: "Chat: explanation in the options for a message the server refused.")
            }
    }
}
