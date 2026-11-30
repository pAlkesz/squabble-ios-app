import SwiftUI

/// In place of the chat when the server refused to hand it over and there's nothing cached to
/// show instead: the logo bird standing still and dimmed, what happened, and a way to ask again. Not for
/// being offline, which only means waiting (`ChatLoadingView`).
struct ChatLoadFailedView: View {
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            SquabLogoView(color: .white)
                .frame(width: 76)
                // Still, and dimmed: the hopping bird that gave up.
                .opacity(0.5)
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text("The chat won't load", comment: "Chat: title when the messages couldn't be loaded.")
                    .font(.headline)
                Text("Something went wrong on our side. The receipts are safe, they're just not talking to us.", comment: "Chat: explanation when the messages couldn't be loaded.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
        .padding(32)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    ZStack {
        SquabbleBackdrop()
        ChatLoadFailedView {}
    }
    .foregroundStyle(.white)
}
