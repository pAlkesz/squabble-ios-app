import SwiftUI

/// Under a message the server refused: says so, and opens the options to send it again or
/// throw it away.
struct ChatUnsentLabel: View {
    let onTap: () -> Void

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            Button(action: onTap) {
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
        }
        .padding(.trailing, 4)
    }
}
