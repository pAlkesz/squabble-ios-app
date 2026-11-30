import SwiftUI

/// Under a message the server refused: says so, and opens the options to send it again or
/// throw it away. The options hang off this line, so they point at the message rather than
/// the middle of the page; a long press on the bubble opens them here too.
struct ChatUnsentLabel: View {
    @Binding var isShowingOptions: Bool
    let onRetry: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            Button {
                isShowingOptions = true
            } label: {
                Label {
                    Text("Not sent. Tap to try again.", comment: "Chat: under a message the server refused; tapping it offers to send it again or delete it.")
                } icon: {
                    Image(systemName: "exclamationmark.circle.fill")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.red)
                .padding(.vertical, 4)
                .padding(.horizontal, 6)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .confirmationDialog(
                Text("Not sent", comment: "Chat: title of the options for a message the server refused."),
                isPresented: $isShowingOptions,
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
        .padding(.trailing, 4)
    }
}
