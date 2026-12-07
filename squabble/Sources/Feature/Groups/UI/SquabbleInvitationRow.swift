import SwiftUI

/// An invitation in a list of squabbles (docs/specs/groups.md, "Where invitations show"):
/// laid out like `SquabbleRow`, with who sent it and when. Its picture has an envelope: not in
/// yet. Among squabbles (the full list) it also has a dashed outline where their rows have a
/// balance tint, fading out the same way; home's Invitations tile needs no telling apart.
/// Opening it is how it's answered, so it carries no buttons.
struct SquabbleInvitationRow: View {
    let invitation: SquabbleInvitation
    var pictureSize: CGFloat = 56
    var secondaryOpacity = 0.6
    var showsOutline = true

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
        .background {
            if showsOutline { outline }
        }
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

    /// Inset like `SquabbleRow`'s tint and fading out to the right with its stops, so the two
    /// read as the same shape; the dashes fade with it.
    private var outline: some View {
        let shape = RoundedRectangle(cornerRadius: SquabbleMetrics.cornerRadius)
        return shape
            .fill(Self.fade(0.12))
            .overlay { shape.strokeBorder(Self.fade(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
    }

    /// `SquabbleRow`'s tint stops (full, a third by the middle, none at the end), in white.
    private static func fade(_ strength: Double) -> LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .white.opacity(strength), location: 0),
                .init(color: .white.opacity(strength / 3), location: 0.55),
                .init(color: .white.opacity(0), location: 1),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    static func invitedBy(_ invitation: SquabbleInvitation) -> String {
        invitation.invitedByName.isEmpty
            ? String(localized: "You're invited. Nobody's paying for you, though.", comment: "Home: under an invitation whose inviter's account is gone.")
            : String(localized: "\(invitation.invitedByName) wants you in", comment: "Home: under an invitation to a squabble; the inviter's name.")
    }
}
