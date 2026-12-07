import SwiftUI

/// An invitation in a list of squabbles (docs/specs/groups.md, "Where invitations show"):
/// laid out like `SquabbleRow`, with who sent it and when. Where a squabble's row has its balance
/// tint, this one has a dashed outline, and its picture an envelope: not in yet. Opening it is
/// how it's answered, so it carries no buttons.
struct SquabbleInvitationRow: View {
    let invitation: SquabbleInvitation
    var pictureSize: CGFloat = 56
    var secondaryOpacity = 0.6

    var body: some View {
        HStack(spacing: 14) {
            SquabbleImageView(invitation.image, size: pictureSize)
                .overlay(alignment: .bottomTrailing) { badge }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: invitation.name)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Text(verbatim: Self.invitedBy(invitation))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(secondaryOpacity))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let invitedAt = invitation.invitedAt {
                    Text(verbatim: ActivityDate.text(for: invitedAt))
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(secondaryOpacity))
                        .fixedSize()
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background { outline }
        .contentShape(.rect)
    }

    private var badge: some View {
        Image(systemName: "envelope.fill")
            .font(.system(size: pictureSize * 0.2, weight: .semibold))
            .foregroundStyle(Color.backdropDeep)
            .frame(width: pictureSize * 0.4, height: pictureSize * 0.4)
            .background(.white, in: .circle)
            .overlay { Circle().stroke(Color.backdropDeep, lineWidth: 2) }
            .offset(x: 3, y: 3)
            .accessibilityHidden(true)
    }

    /// Inset like `SquabbleRow`'s tint, and fading the same way from the left.
    private var outline: some View {
        let shape = RoundedRectangle(cornerRadius: SquabbleMetrics.cornerRadius)
        return shape
            .fill(LinearGradient(colors: [.white.opacity(0.1), .white.opacity(0)], startPoint: .leading, endPoint: .trailing))
            .overlay { shape.strokeBorder(.white.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
    }

    static func invitedBy(_ invitation: SquabbleInvitation) -> String {
        invitation.invitedByName.isEmpty
            ? String(localized: "You're invited. Nobody's paying for you, though.", comment: "Home: under an invitation whose inviter's account is gone.")
            : String(localized: "\(invitation.invitedByName) wants you in", comment: "Home: under an invitation to a squabble; the inviter's name.")
    }
}
