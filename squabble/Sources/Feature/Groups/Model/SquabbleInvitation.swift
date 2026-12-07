import Foundation

/// An invitation to join a squabble, from someone the user hasn't squabbled with
/// (`users/{uid}/invitations/{groupID}`). It carries a copy of the squabble's name and
/// picture, as the invited person can't read the group yet. See docs/specs/groups.md,
/// "Adding people".
nonisolated struct SquabbleInvitation: Identifiable, Equatable, Sendable {
    /// The squabble's id.
    let id: String
    var name: String
    var image: SquabbleImage
    var invitedBy: String
    /// Empty once the inviter's account is gone.
    var invitedByName: String
    var invitedByAvatar: Avatar?
    var invitedAt: Date?
    /// How many members the squabble had when the invitation was sent; missing on older ones.
    var memberCount: Int?
}
