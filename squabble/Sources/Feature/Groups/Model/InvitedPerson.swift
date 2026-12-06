import Foundation

/// Someone with an open invitation to a squabble (`invited.{uid}` on the group, written by
/// `addMember`). They aren't a member until they accept.
nonisolated struct InvitedPerson: Identifiable, Equatable, Sendable {
    let id: String
    var displayName: String
    var handle: Handle?
    var avatar: Avatar
    var invitedBy: String?
    var invitedAt: Date?
}
