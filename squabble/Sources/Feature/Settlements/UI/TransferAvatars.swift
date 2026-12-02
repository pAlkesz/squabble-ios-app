import SwiftUI

/// Who money goes from and to, as two avatars with an arrow between them: on a payment the payer
/// and the receiver, on a reminder whoever owes and whoever's owed. Sits where a bill shows the
/// avatars of who shares it. Decoration: the bubble's text says the same for VoiceOver.
struct TransferAvatars: View {
    let from: String
    let to: String
    let group: SquabbleGroup

    private static let avatarSize: CGFloat = 24

    var body: some View {
        HStack(spacing: 6) {
            AvatarView(BillText.avatar(of: from, in: group), size: Self.avatarSize)
            Image(systemName: "arrow.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.7))
            AvatarView(BillText.avatar(of: to, in: group), size: Self.avatarSize)
        }
        .accessibilityHidden(true)
    }
}
