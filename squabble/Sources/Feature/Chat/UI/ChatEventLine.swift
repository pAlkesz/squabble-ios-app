import SwiftUI

/// A membership line between the bubbles: small, centred, and nothing to tap.
struct ChatEventLine: View {
    let event: ChatEvent
    let text: String

    var body: some View {
        Label {
            Text(verbatim: text)
        } icon: {
            if event.kind == .challenge {
                Image(.crossedSwords)
            } else {
                Image(systemName: ChatEventText.systemImage(for: event.kind))
            }
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.white.opacity(0.65))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
    }
}
