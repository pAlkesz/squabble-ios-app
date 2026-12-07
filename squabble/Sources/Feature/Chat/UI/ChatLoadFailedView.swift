import SwiftUI

/// In place of the chat when the server refused to hand it over and there's nothing cached to
/// show instead: what happened, and a way to ask again. Not for being offline, which only
/// means waiting (`ChatLoadingView`).
struct ChatLoadFailedView: View {
    let onRetry: () -> Void

    var body: some View {
        SquabblePlaceholder(
            systemImage: "exclamationmark",
            title: Text("The chat won't load", comment: "Chat: title when the messages couldn't be loaded."),
            message: Text("Something went wrong on our side. The receipts are safe, they're just not talking to us.", comment: "Chat: explanation when the messages couldn't be loaded.")
        ) {
            Button(action: onRetry) {
                Label {
                    Text("Try again", comment: "Button that retries something that failed: loading, sending, making a link.")
                } icon: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .buttonStyle(.squabblePrimary)
            .frame(maxWidth: 220)
        }
    }
}
