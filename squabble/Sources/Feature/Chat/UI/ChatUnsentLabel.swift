import SwiftUI

/// Under a message the server refused, inside its row: says so. The message and this line
/// together open the options (`ChatUnsentOptions`).
struct ChatUnsentLabel: View {
    var body: some View {
        Label {
            Text("Not sent. Tap to try again.", comment: "Chat: under a message the server refused; tapping it offers to send it again or delete it.")
        } icon: {
            Image(systemName: "exclamationmark.circle.fill")
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.red)
        .padding(.horizontal, 6)
    }
}
